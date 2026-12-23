/* call-id: 715068 */
/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - zero hist with 32-byte AVX stores (+ scalar tail)
 *   - if nbins is small enough, build 4 private histograms (hist itself plus
 *     3 temporaries on the stack) so that four consecutive elements can be
 *     incremented without read-modify-write conflicts, then merge with AVX2
 *   - otherwise use a single table with a 4x unrolled loop
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               /* n     */
    mov     %rsi, %r9               /* data  */
    mov     %rdx, %r10              /* nbins */
    mov     %rcx, %r11              /* hist  (= copy 0) */

    vpxor   %xmm0, %xmm0, %xmm0

/* ---- hist[0..nbins-1] = 0 ---------------------------------------------- */
    lea     0(,%r10,8), %rcx        /* byte size of hist */
    xor     %rax, %rax
    .p2align 4
.Lz1:
    lea     32(%rax), %rdx
    cmp     %rcx, %rdx
    ja      .Lz2
    vmovdqu %ymm0, (%r11,%rax)
    mov     %rdx, %rax
    jmp     .Lz1
.Lz2:
    cmp     %rcx, %rax
    jae     .Lzdone
    movq    $0, (%r11,%rax)
    add     $8, %rax
    jmp     .Lz2
.Lzdone:

/* ---- pick a path ------------------------------------------------------- */
    test    %r8, %r8
    jle     .Ldone
    cmp     $2048, %r10             /* nbins too big -> single table       */
    ja      .Lsimple
    cmp     $16, %r8                /* n too small -> not worth splitting  */
    jb      .Lsimple

/* ---- allocate and zero 3 private copies on the stack ------------------- */
    lea     31(%rcx), %rax
    and     $-32, %rax              /* padded bytes per copy */
    mov     %rax, %r15
    lea     (%rax,%rax,2), %rax     /* 3 * padded */
    sub     %rax, %rsp
    and     $-32, %rsp
    mov     %rsp, %r12              /* copy 1 */
    lea     (%r12,%r15), %r13       /* copy 2 */
    lea     (%r13,%r15), %r14       /* copy 3 */

    xor     %rdx, %rdx
    .p2align 4
.Lz3:
    vmovdqu %ymm0, (%r12,%rdx)
    add     $32, %rdx
    cmp     %rax, %rdx
    jb      .Lz3

/* ---- main 4-way loop: one increment per private copy ------------------- */
    lea     (%r9,%r8,8), %r15       /* end of data */
    mov     %r8, %rdx
    and     $-4, %rdx
    lea     (%r9,%rdx,8), %rbx      /* end of 4-element blocks */
    mov     %r9, %rsi               /* cursor */
    cmp     %rbx, %rsi
    jae     .Ltail
    .p2align 4
.Lmain:
    mov     (%rsi), %rax
    mov     8(%rsi), %rcx
    mov     16(%rsi), %rdx
    mov     24(%rsi), %rdi
    add     $32, %rsi
    incq    (%r11,%rax,8)
    incq    (%r12,%rcx,8)
    incq    (%r13,%rdx,8)
    incq    (%r14,%rdi,8)
    cmp     %rbx, %rsi
    jb      .Lmain
.Ltail:
    cmp     %r15, %rsi
    jae     .Lmerge
    mov     (%rsi), %rax
    add     $8, %rsi
    incq    (%r11,%rax,8)
    jmp     .Ltail

/* ---- merge the four copies into hist ----------------------------------- */
.Lmerge:
    mov     %r10, %rdx
    and     $-4, %rdx               /* elements handled 4 at a time */
    xor     %rax, %rax
    cmp     %rdx, %rax
    jae     .Lmtail
    .p2align 4
.Lmloop:
    vmovdqu (%r11,%rax,8), %ymm1
    vpaddq  (%r12,%rax,8), %ymm1, %ymm1
    vmovdqu (%r13,%rax,8), %ymm2
    vpaddq  (%r14,%rax,8), %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1
    vmovdqu %ymm1, (%r11,%rax,8)
    add     $4, %rax
    cmp     %rdx, %rax
    jb      .Lmloop
.Lmtail:
    cmp     %r10, %rax
    jae     .Ldone
    mov     (%r12,%rax,8), %rcx
    add     (%r13,%rax,8), %rcx
    add     (%r14,%rax,8), %rcx
    add     %rcx, (%r11,%rax,8)
    add     $1, %rax
    jmp     .Lmtail

/* ---- single-table path ------------------------------------------------- */
.Lsimple:
    lea     (%r9,%r8,8), %r15
    mov     %r8, %rdx
    and     $-4, %rdx
    lea     (%r9,%rdx,8), %rbx
    mov     %r9, %rsi
    cmp     %rbx, %rsi
    jae     .Ls2
    .p2align 4
.Ls1:
    mov     (%rsi), %rax
    mov     8(%rsi), %rcx
    mov     16(%rsi), %rdx
    mov     24(%rsi), %rdi
    add     $32, %rsi
    incq    (%r11,%rax,8)
    incq    (%r11,%rcx,8)
    incq    (%r11,%rdx,8)
    incq    (%r11,%rdi,8)
    cmp     %rbx, %rsi
    jb      .Ls1
.Ls2:
    cmp     %r15, %rsi
    jae     .Ldone
    mov     (%rsi), %rax
    add     $8, %rsi
    incq    (%r11,%rax,8)
    jmp     .Ls2

.Ldone:
    vzeroupper
    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
