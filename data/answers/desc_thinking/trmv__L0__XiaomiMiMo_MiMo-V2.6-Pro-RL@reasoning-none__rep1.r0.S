    .text
    .globl trmv
    .type trmv, @function
trmv:
    push    %rbp
    mov     %rsp, %rbp

    /* rdi = n */
    /* rsi = L  (base pointer, advanced per row) */
    /* rdx = x  (base, fixed) */
    /* rcx = y  (base, advanced per element, we will use r8) */

    cmp     $1, %rdi
    jl      .Lend_make_zero

    /* zero out y[0..n-1] */
    mov     %rcx, %r8
    xor     %eax, %eax
    mov     %rdi, %r9
    vpxor   %xmm0, %xmm0, %xmm0
    cmp     $4, %r9
    jb      .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%r8)
    add     $32, %r8
    sub     $4, %r9
    cmp     $4, %r9
    jae     .Lzero_vec
    /* tail */
.Lzero_tail:
    test    %r9, %r9
    jz      .Lzero_done
.Lzero_scalar:
    movsd   %xmm0, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .Lzero_scalar
.Lzero_done:

.Lend_make_zero:

    /* main loop over rows i = 0..n-1 */
    xor     %r10, %r10              /* i */
    mov     %rcx, %r11              /* r11 = &y[i], advances */
    mov     %rsi, %r12              /* r12 = &L[i*n], advances */

.Lrow:
    cmp     %rdi, %r10
    jge     .Ldone

    /* compute dot product of row r12[0..i] with x[0..i] */
    /* length = i+1 */
    mov     %r10, %r13
    inc     %r13                    /* len = i+1 */

    vpxor   %ymm0, %ymm0, %ymm0     /* acc vector */
    vxorps  %xmm1, %xmm1, %xmm1     /* scalar acc */
    mov     %rdx, %rsi              /* x ptr */
    mov     %r12, %r8               /* L row ptr */
    mov     %r13, %r9               /* remaining */

    cmp     $4, %r9
    jb      .Ldot_scalar

.Ldot_vec:
    vmovupd (%r8), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r8
    add     $32, %rsi
    sub     $4, %r9
    cmp     $4, %r9
    jae     .Ldot_vec

    /* horizontal reduce ymm0 -> xmm1 */
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm1
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

.Ldot_scalar:
    test    %r9, %r9
    jz      .Ldot_done
.Ldot_sc_loop:
    vmovsd  (%r8), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    add     $8, %r8
    add     $8, %rsi
    dec     %r9
    jnz     .Ldot_sc_loop
.Ldot_done:

    /* store y[i] */
    vmovsd  %xmm1, (%r11)

    /* advance pointers */
    inc     %r10
    add     $8, %r11
    /* r12 += n*8 */
    mov     %rdi, %rax
    lea     (%r12, %rax, 8), %r12

    jmp     .Lrow

.Ldone:
    vzeroupper
    pop     %rbp
    ret
    .size trmv, .-trmv
