    .text
    .globl trmv
    .type trmv, @function
trmv:
    push    %rbp
    mov     %rsp, %rbp

    /* Save callee-saved registers we use */
    push    %r12
    push    %r13

    /* %rdi = n */
    /* %rsi = L */
    /* %rdx = x */
    /* %rcx = y */

    /* ---------- zero out y[0..n-1] ---------- */
    cmp     $1, %rdi
    jl      .Ldone

    mov     %rcx, %r8               /* r8 walks over y */
    mov     %rdi, %r9               /* r9 = remaining count */
    vpxor   %xmm0, %xmm0, %xmm0     /* all-zero */

    cmp     $4, %r9
    jb      .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%r8)
    add     $32, %r8
    sub     $4, %r9
    cmp     $4, %r9
    jae     .Lzero_vec

.Lzero_scalar:
    test    %r9, %r9
    jz      .Lzero_done
.Lzero_sc_loop:
    movsd   %xmm0, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .Lzero_sc_loop
.Lzero_done:

    /* ---------- main loop over rows i = 0..n-1 ---------- */
    xor     %r10, %r10              /* r10 = i */
    mov     %rcx, %r11              /* r11 = &y[i], advances by 8 */
    mov     %rsi, %r12              /* r12 = &L[i*n], advances by n*8 */

.Lrow:
    cmp     %rdi, %r10
    jge     .Ldone

    /* dot product of row r12[0..i] with x[0..i], length = i+1 */
    mov     %r10, %r13
    inc     %r13                    /* r13 = i+1 */

    vpxor   %ymm0, %ymm0, %ymm0     /* vector accumulator */
    vxorps  %xmm1, %xmm1, %xmm1     /* scalar accumulator */
    mov     %rdx, %r8               /* r8 walks x */
    mov     %r12, %r9               /* r9 walks L row */
    mov     %r13, %rax              /* rax = remaining */

    cmp     $4, %rax
    jb      .Ldot_scalar

.Ldot_vec:
    vmovupd (%r9), %ymm2
    vmovupd (%r8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r9
    add     $32, %r8
    sub     $4, %rax
    cmp     $4, %rax
    jae     .Ldot_vec

    /* horizontal reduce ymm0 into xmm1 */
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm1
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

.Ldot_scalar:
    test    %rax, %rax
    jz      .Ldot_done
.Ldot_sc_loop:
    vmovsd  (%r9), %xmm2
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    add     $8, %r9
    add     $8, %r8
    dec     %rax
    jnz     .Ldot_sc_loop
.Ldot_done:

    /* store y[i] */
    vmovsd  %xmm1, (%r11)

    /* advance pointers and i */
    inc     %r10
    add     $8, %r11
    lea     (%r12, %rdi, 8), %r12   /* r12 += n*8 */

    jmp     .Lrow

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size trmv, .-trmv
