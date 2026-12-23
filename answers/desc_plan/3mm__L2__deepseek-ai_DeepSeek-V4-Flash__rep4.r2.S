.globl mm3
.text

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V ABI:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   stack+8  = A
#   stack+16 = B
#   stack+24 = F
#   stack+32 = C
#   stack+40 = D
#   stack+48 = G

mm3:
    # Save callee-saved integer registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Reserve space for xmm6-xmm15 (10 * 16 = 160 bytes)
    subq $160, %rsp
    movups %xmm6, 0(%rsp)
    movups %xmm7, 16(%rsp)
    movups %xmm8, 32(%rsp)
    movups %xmm9, 48(%rsp)
    movups %xmm10, 64(%rsp)
    movups %xmm11, 80(%rsp)
    movups %xmm12, 96(%rsp)
    movups %xmm13, 112(%rsp)
    movups %xmm14, 128(%rsp)
    movups %xmm15, 144(%rsp)

    # Now stack layout (relative to current rsp):
    # 0-159: saved xmm registers
    # 160:   saved r15
    # 168:   saved r14
    # 176:   saved r13
    # 184:   saved r12
    # 192:   saved rbx
    # 200:   saved rbp
    # 208:   return address
    # 216:   A
    # 224:   B
    # 232:   F
    # 240:   C
    # 248:   D
    # 256:   G

    # Load stack arguments
    movq 216(%rsp), %r10        # A
    movq 224(%rsp), %r11        # B
    movq 232(%rsp), %r12        # F
    movq 240(%rsp), %r13        # C
    movq 248(%rsp), %r14        # D
    movq 256(%rsp), %r15        # G

    # ------------------------------------------------------------
    # Zero G (ni * nl elements)
    movq %rdi, %rax             # ni
    imulq %rcx, %rax            # ni * nl
    testq %rax, %rax
    jz .LzeroG_done
    movq %r15, %rbx             # G pointer
    vxorpd %ymm0, %ymm0, %ymm0
.LzeroG_loop:
    vmovupd %ymm0, (%rbx)
    addq $32, %rbx
    subq $4, %rax
    cmpq $4, %rax
    jge .LzeroG_loop
.LzeroG_tail:
    testq %rax, %rax
    jle .LzeroG_done
    movsd %xmm0, (%rbx)
    addq $8, %rbx
    decq %rax
    jmp .LzeroG_tail
.LzeroG_done:

    # ------------------------------------------------------------
    # Zero E (ni * nj elements)
    movq %rdi, %rax             # ni
    imulq %rsi, %rax            # ni * nj
    testq %rax, %rax
    jz .LzeroE_done
    movq %r9, %rbx              # E pointer
    vxorpd %ymm0, %ymm0, %ymm0
.LzeroE_loop:
    vmovupd %ymm0, (%rbx)
    addq $32, %rbx
    subq $4, %rax
    cmpq $4, %rax
    jge .LzeroE_loop
.LzeroE_tail:
    testq %rax, %rax
    jle .LzeroE_done
    movsd %xmm0, (%rbx)
    addq $8, %rbx
    decq %rax
    jmp .LzeroE_tail
.LzeroE_done:

    # ------------------------------------------------------------
    # Phase 1: Compute E = A * B (outer product over k)
    #   for k = 0 .. nk-1
    #     B_row = B + k*nj*8
    #     for i = 0 .. ni-1
    #       alpha = A[i*nk + k]
    #       E_row = E + i*nj*8
    #       for j = 0 .. nj-1 (vector of 4 with tail)
    #
    # We'll use:
    #   rbx = nk (outer limit)
    #   rbp = k  (outer counter)
    #   r8  = B_row (temp)
    #   r9  = E (we'll use r15 for E_row? but r15 holds G; we'll save/restore)
    #   r14 = i loop counter

    movq %rdx, %rbx             # nk
    xorl %ebp, %ebp             # k = 0

.Lk_loop:
    cmpq %rbx, %rbp
    jge .Lk_done

    # B_row = B + k*nj*8
    movq %rbp, %rax
    imulq %rsi, %rax            # k*nj
    shlq $3, %rax
    leaq (%r11,%rax), %r8       # r8 = B_row

    # i loop
    xorl %r14d, %r14d           # i = 0
.Li_loop1:
    cmpq %rdi, %r14
    jge .Li_done1

    # alpha = A[i*nk + k]
    movq %r14, %rax
    imulq %rbx, %rax            # i*nk
    addq %rbp, %rax
    movsd (%r10,%rax,8), %xmm1

    # E_row = E + i*nj*8
    movq %r14, %rax
    imulq %rsi, %rax            # i*nj
    shlq $3, %rax
    leaq (%r9,%rax), %r15       # r15 = E_row (temporary; we'll restore later)

    # j loop over nj
    xorl %ecx, %ecx             # j = 0
.Lj_loop1:
    cmpq %rsi, %rcx
    jge .Lj_done1

    # Check if >=4 remaining
    movq %rsi, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .Lj_tail1

    # Vector of 4
    vmovupd (%r8,%rcx,8), %ymm0
    vbroadcastsd %xmm1, %ymm2
    vmulpd %ymm0, %ymm2, %ymm3
    vmovupd (%r15,%rcx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rcx,8)

    addq $4, %rcx
    jmp .Lj_loop1

.Lj_tail1:
    # Scalar one element
    movsd (%r8,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%r15,%rcx,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%rcx,8)
    incq %rcx
    jmp .Lj_loop1

.Lj_done1:
    incq %r14
    jmp .Li_loop1

.Li_done1:
    incq %rbp
    jmp .Lk_loop

.Lk_done:

    # Restore r15 = G
    movq 256(%rsp), %r15

    # ------------------------------------------------------------
    # Phase 2: Compute F = C * D (outer product over nm)
    #   for k = 0 .. nm-1
    #     D_row = D + k*nl*8
    #     for i = 0 .. nj-1
    #       alpha = C[i*nm + k]
    #       F_row = F + i*nl*8
    #       for j = 0 .. nl-1 (vector of 4 with tail)
    #
    # We need zero F first.
    movq %rsi, %rax             # nj
    imulq %rcx, %rax            # nj * nl
    testq %rax, %rax
    jz .LzeroF_done
    movq %r12, %rbx             # F pointer
    vxorpd %ymm0, %ymm0, %ymm0
.LzeroF_loop:
    vmovupd %ymm0, (%rbx)
    addq $32, %rbx
    subq $4, %rax
    cmpq $4, %rax
    jge .LzeroF_loop
.LzeroF_tail:
    testq %rax, %rax
    jle .LzeroF_done
    movsd %xmm0, (%rbx)
    addq $8, %rbx
    decq %rax
    jmp .LzeroF_tail
.LzeroF_done:

    # Outer product loop
    movq %r8, %rbx              # nm (outer limit)
    xorl %ebp, %ebp             # k2
.Lk2_loop:
    cmpq %rbx, %rbp
    jge .Lk2_done

    # D_row = D + k2*nl*8
    movq %rbp, %rax
    imulq %rcx, %rax            # k2*nl
    shlq $3, %rax
    leaq (%r14,%rax), %r8       # r8 = D_row

    # i loop over rows (nj)
    xorl %r14d, %r14d           # i2 = 0
.Li2_loop:
    cmpq %rsi, %r14
    jge .Li2_done

    # alpha = C[i2*nm + k2]
    movq %r14, %rax
    imulq %rbx, %rax            # i2*nm
    addq %rbp, %rax
    movsd (%r13,%rax,8), %xmm1

    # F_row = F + i2*nl*8
    movq %r14, %rax
    imulq %rcx, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %r9       # r9 = F_row

    # j loop over nl
    xorl %edx, %edx             # j2 = 0
.Lj2_loop:
    cmpq %rcx, %rdx
    jge .Lj2_done

    # Check remaining
    movq %rcx, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .Lj2_tail

    vmovupd (%r8,%rdx,8), %ymm0
    vbroadcastsd %xmm1, %ymm2
    vmulpd %ymm0, %ymm2, %ymm3
    vmovupd (%r9,%rdx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rdx,8)

    addq $4, %rdx
    jmp .Lj2_loop

.Lj2_tail:
    movsd (%r8,%rdx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%r9,%rdx,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r9,%rdx,8)
    incq %rdx
    jmp .Lj2_loop

.Lj2_done:
    incq %r14
    jmp .Li2_loop

.Li2_done:
    incq %rbp
    jmp .Lk2_loop

.Lk2_done:

    # ------------------------------------------------------------
    # Phase 3: Compute G = E * F (outer product over nj)
    #   for k = 0 .. nj-1
    #     F_row = F + k*nl*8
    #     for i = 0 .. ni-1
    #       alpha = E[i*nj + k]
    #       G_row = G + i*nl*8
    #       for j = 0 .. nl-1 (vector of 4 with tail)
    #
    # Registers at this point:
    #   rdi = ni, rsi = nj, rcx = nl
    #   r9  = E, r12 = F, r15 = G
    #   r10 = A, r11 = B (no longer needed)
    #   r13 = C, r14 = D (no longer needed)
    #
    movq %rsi, %rbx             # nj (outer limit)
    xorl %ebp, %ebp             # k3
.Lk3_loop:
    cmpq %rbx, %rbp
    jge .Lk3_done

    # F_row = F + k3*nl*8
    movq %rbp, %rax
    imulq %rcx, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %r8       # r8 = F_row

    # i loop over rows of G (ni)
    xorl %r14d, %r14d           # i3 = 0
.Li3_loop:
    cmpq %rdi, %r14
    jge .Li3_done

    # alpha = E[i3*nj + k3]
    movq %r14, %rax
    imulq %rsi, %rax            # i3*nj
    addq %rbp, %rax
    movsd (%r9,%rax,8), %xmm1

    # G_row = G + i3*nl*8
    movq %r14, %rax
    imulq %rcx, %rax
    shlq $3, %rax
    leaq (%r15,%rax), %r10      # r10 = G_row (A no longer needed)

    # j loop over nl
    xorl %edx, %edx             # j3
.Lj3_loop:
    cmpq %rcx, %rdx
    jge .Lj3_done

    # Check remaining
    movq %rcx, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .Lj3_tail

    vmovupd (%r8,%rdx,8), %ymm0
    vbroadcastsd %xmm1, %ymm2
    vmulpd %ymm0, %ymm2, %ymm3
    vmovupd (%r10,%rdx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rdx,8)

    addq $4, %rdx
    jmp .Lj3_loop

.Lj3_tail:
    movsd (%r8,%rdx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%r10,%rdx,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r10,%rdx,8)
    incq %rdx
    jmp .Lj3_loop

.Lj3_done:
    incq %r14
    jmp .Li3_loop

.Li3_done:
    incq %rbp
    jmp .Lk3_loop

.Lk3_done:

    # ------------------------------------------------------------
    # Epilogue
    movups 0(%rsp), %xmm6
    movups 16(%rsp), %xmm7
    movups 32(%rsp), %xmm8
    movups 48(%rsp), %xmm9
    movups 64(%rsp), %xmm10
    movups 80(%rsp), %xmm11
    movups 96(%rsp), %xmm12
    movups 112(%rsp), %xmm13
    movups 128(%rsp), %xmm14
    movups 144(%rsp), %xmm15

    addq $160, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
