    .text
    .globl mm3
    .type mm3, @function

    # Compute X = Y * Z, where X is p x q, Y is p x r, and Z is r x q.
    #
    # Macro arguments:
    #   preg  register containing p
    #   rreg  register containing r
    #   qreg  register containing q
    #   xsrc  register or memory operand containing X's address
    #   ysrc  register or memory operand containing Y's address
    #   zsrc  register or memory operand containing Z's address
    #
    # Register usage inside the expansion:
    #   rbx  row index i
    #   r13  current row of X
    #   r14  current row of Y
    #   rbp  inner index k
    #   r15  current row of Z
    #   r12  base address of Z
    #   rax  column index j / temporary
    #   r10  q rounded down to a multiple of four
    #   r11  row stride of X and Z, in bytes
    .macro MM3_PRODUCT preg, rreg, qreg, xsrc, ysrc, zsrc
    mov \xsrc, %r13
    mov \ysrc, %r14
    mov \zsrc, %r12

    mov \qreg, %r10
    and $-4, %r10
    lea 0(,\qreg,8), %r11

    xor %ebx, %ebx
.Lmm3_outer\@:
    cmp \preg, %rbx
    jge .Lmm3_done\@

    # Clear row i of X, including both vector and scalar portions.
    vxorpd %ymm1, %ymm1, %ymm1
    xor %eax, %eax
.Lmm3_zero_vector\@:
    cmp %r10, %rax
    jge .Lmm3_zero_tail\@
    vmovups %ymm1, (%r13,%rax,8)
    add $4, %rax
    jmp .Lmm3_zero_vector\@

.Lmm3_zero_tail\@:
    cmp \qreg, %rax
    jge .Lmm3_zero_done\@
    vmovsd %xmm1, (%r13,%rax,8)
    inc %rax
    jmp .Lmm3_zero_tail\@

.Lmm3_zero_done\@:
    xor %ebp, %ebp
    mov %r12, %r15

.Lmm3_k_loop\@:
    cmp \rreg, %rbp
    jge .Lmm3_row_done\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xor %eax, %eax

.Lmm3_j_vector\@:
    cmp %r10, %rax
    jge .Lmm3_j_tail\@

    vmovups (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovups (%r13,%rax,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r13,%rax,8)

    add $4, %rax
    jmp .Lmm3_j_vector\@

.Lmm3_j_tail\@:
    cmp \qreg, %rax
    jge .Lmm3_k_next\@

    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r13,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)

    inc %rax
    jmp .Lmm3_j_tail\@

.Lmm3_k_next\@:
    inc %rbp
    add %r11, %r15
    jmp .Lmm3_k_loop\@

.Lmm3_row_done\@:
    add %r11, %r13
    lea 0(,\rreg,8), %rax
    add %rax, %r14
    inc %rbx
    jmp .Lmm3_outer\@

.Lmm3_done\@:
    .endm

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # After the six pushes, stack arguments are:
    #   56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F,
    #   80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G.

    # E = A * B:  p = ni, r = nk, q = nj.
    MM3_PRODUCT %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    # F = C * D:  p = nj, r = nm, q = nl.
    MM3_PRODUCT %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    # G = E * F:  p = ni, r = nj, q = nl.
    MM3_PRODUCT %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx

    vzeroupper
    ret

    .purgem MM3_PRODUCT
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
