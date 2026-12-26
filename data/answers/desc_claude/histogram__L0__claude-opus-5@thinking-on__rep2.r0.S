/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - For small nbins (<= 256) and reasonably large n, use 4 private
 *     histogram copies on the stack so that 4 increments per iteration are
 *     independent (avoids store-to-load-forwarding serialization when the
 *     same bin repeats), then merge with AVX2.
 *   - Otherwise accumulate directly into hist with a 4x unrolled loop.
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

    vpxor   %xmm0, %xmm0, %xmm0

    cmp     $256, %rdx                  /* nbins small enough for 4 copies? */
    ja      .Lsingle
    cmp     $64, %rdi                   /* enough work to amortize merge?   */
    jb      .Lsingle

/* ---------------- 4-copy path ---------------- */
    lea     31(,%rdx,8), %r9
    and     $-32, %r9                   /* stride (bytes) per copy, mult. 32 */
    mov     %r9, %r10
    shl     $2, %r10                    /* total bytes for 4 copies          */

    sub     %r10, %rsp
    and     $-32, %rsp                  /* 32-byte aligned scratch area      */
    mov     %rsp, %r11                  /* copy 0 */
    lea     (%r11,%r9), %r12            /* copy 1 */
    lea     (%r12,%r9), %r13            /* copy 2 */
    lea     (%r13,%r9), %r14            /* copy 3 */
    mov     %rdx, %rbx                  /* keep nbins */

    /* zero the whole scratch area (r10 >= 32, multiple of 32) */
    xor     %rax, %rax
    .p2align 4
.Lmzero:
    vmovdqa %ymm0, (%r11,%rax)
    add     $32, %rax
    cmp     %r10, %rax
    jb      .Lmzero

    mov     %rdi, %r15
    and     $-4, %r15                   /* n rounded down to multiple of 4 */
    xor     %rax, %rax
    test    %r15, %r15
    jz      .Lmtail

    .p2align 4
.Lmloop:
    mov     (%rsi,%rax,8), %r8
    mov     8(%rsi,%rax,8), %rdx
    incq    (%r11,%r8,8)
    incq    (%r12,%rdx,8)
    mov     16(%rsi,%rax,8), %r8
    mov     24(%rsi,%rax,8), %rdx
    incq    (%r13,%r8,8)
    incq    (%r14,%rdx,8)
    add     $4, %rax
    cmp     %r15, %rax
    jb      .Lmloop

.Lmtail:
    cmp     %rdi, %rax
    jae     .Lmerge
    mov     (%rsi,%rax,8), %r8
    incq    (%r11,%r8,8)
    inc     %rax
    jmp     .Lmtail

.Lmerge:
    mov     %rbx, %r10
    and     $-4, %r10
    xor     %rax, %rax
    test    %r10, %r10
    jz      .Lmerge_tail

    .p2align 4
.Lmerge_loop:
    vmovdqa (%r11,%rax,8), %ymm1
    vpaddq  (%r12,%rax,8), %ymm1, %ymm1
    vmovdqa (%r13,%rax,8), %ymm2
    vpaddq  (%r14,%rax,8), %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1
    vmovdqu %ymm1, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lmerge_loop

.Lmerge_tail:
    cmp     %rbx, %rax
    jae     .Ldone
    mov     (%r11,%rax,8), %r8
    add     (%r12,%rax,8), %r8
    add     (%r13,%rax,8), %r8
    add     (%r14,%rax,8), %r8
    mov     %r8, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lmerge_tail

/* ---------------- single-table path ---------------- */
    .p2align 4
.Lsingle:
    /* hist[0..nbins-1] = 0 */
    mov     %rdx, %r9
    and     $-4, %r9
    xor     %rax, %rax
    test    %r9, %r9
    jz      .Lszero_tail

    .p2align 4
.Lszero_loop:
    vmovdqu %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r9, %rax
    jb      .Lszero_loop

.Lszero_tail:
    cmp     %rdx, %rax
    jae     .Lsmain
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lszero_tail

.Lsmain:
    mov     %rdi, %r9
    and     $-4, %r9
    xor     %rax, %rax
    test    %r9, %r9
    jz      .Lstail

    .p2align 4
.Lsloop:
    mov     (%rsi,%rax,8), %r8
    mov     8(%rsi,%rax,8), %r10
    mov     16(%rsi,%rax,8), %r11
    mov     24(%rsi,%rax,8), %rdx
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    add     $4, %rax
    cmp     %r9, %rax
    jb      .Lsloop

.Lstail:
    cmp     %rdi, %rax
    jae     .Ldone
    mov     (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    inc     %rax
    jmp     .Lstail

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
