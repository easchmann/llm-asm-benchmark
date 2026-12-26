# mm2: D = alpha * A * B * C + beta * D
# A is ni x nk, B is nk x nj, C is nj x nl, D is ni x nl, tmp is ni x nj
# All row-major, 64-bit double precision.
#
# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D

.text
.globl mm2
.type mm2, @function

mm2:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10

    # Save alpha and beta to stack
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # Save pointer arguments from the caller's stack
    # After 8 pushes (64 bytes), the original args are:
    # [rsp+64]   = return address
    # [rsp+72]   = B
    # [rsp+80]   = C
    # [rsp+88]   = D
    movq 72(%rsp), %r12    # B
    movq 80(%rsp), %r13    # C
    movq 88(%rsp), %r14    # D

    # r8 = tmp, r9 = A (from entry, not clobbered by our pushes)
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl (from entry)

    # Save sizes and pointers to local stack frame
    lea 64(%rsp), %rbp
    subq $64, %rsp

    # [rbp+0] = ni, [rbp+8] = nj, [rbp+16] = nk, [rbp+24] = nl
    # [rbp+32] = tmp(r8), [rbp+40] = A(r9), [rbp+48] = B(r12)
    # [rbp+56] = C(r13), [rbp+64] = D(r14)
    movq %rdi, 0(%rbp)     # ni
    movq %rsi, 8(%rbp)     # nj
    movq %rdx, 16(%rbp)    # nk
    movq %rcx, 24(%rbp)    # nl
    movq %r8,  32(%rbp)    # tmp
    movq %r9,  40(%rbp)    # A
    movq %r12, 48(%rbp)    # B
    movq %r13, 56(%rbp)    # C
    movq %r14, 64(%rbp)    # D

    # Step 1: tmp = alpha * (A * B)
    # For i in 0..ni-1, j in 0..nj-1:
    #   tmp[i*nj+j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]

    xorl %edi, %edi          # i = 0

.Ls1_i:
    cmpq 0(%rbp), %rdi       # i < ni?
    jge .Ls1_done

    xorl %esi, %esi          # j = 0

.Ls1_j:
    cmpq 8(%rbp), %rsi       # j < nj?
    jge .Ls1_i_done

    # Inner k loop: accumulate dot product of row i of A and column j of B
    xorl %edx, %edx          # k = 0
    xorpd %xmm0, %xmm0       # sum = 0.0

    # Precompute A row base: A + i*nk (in elements)
    movq %rdi, %rax
    movq 16(%rbp), %rcx      # nk
    imulq %rcx, %rax         # rax = i * nk (element offset)

.Ls1_k:
    cmpq 16(%rbp), %rdx      # k < nk?
    jge .Ls1_k_done

    # Load A[i*nk + k]
    movq 40(%rbp), %rcx      # A base
    addq %rdx, %rax          # rax = i*nk + k
    movsd (%rcx, %rax, 8), %xmm1   # A[i*nk+k]

    # Load B[k*nj + j]
    movq %rdx, %rax
    movq 8(%rbp), %rcx       # nj
    imulq %rcx, %rax         # rax = k*nj
    addq %rsi, %rax          # rax = k*nj + j
    movq 48(%rbp), %rcx      # B base
    movsd (%rcx, %rax, 8), %xmm2   # B[k*nj+j]

    # sum += A[i][k] * B[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $1, %rdx
    jmp .Ls1_k

.Ls1_k_done:
    # tmp[i*nj + j] = alpha * sum
    movsd 0(%rsp), %xmm3     # alpha
    mulsd %xmm3, %xmm0       # sum * alpha

    # Store to tmp[i*nj + j]
    movq %rdi, %rax
    movq 8(%rbp), %rcx       # nj
    imulq %rcx, %rax
    addq %rsi, %rax          # rax = i*nj + j
    movq 32(%rbp), %rcx      # tmp base
    movsd %xmm0, (%rcx, %rax, 8)

    addq $1, %rsi
    jmp .Ls1_j

.Ls1_i_done:
    addq $1, %rdi
    jmp .Ls1_i

.Ls1_done:
    # Step 2: D = tmp * C + beta * D
    # For i in 0..ni-1, l in 0..nl-1:
    #   D[i*nl+l] = sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l] + beta * D[i*nl+l]

    xorl %edi, %edi          # i = 0

.Ls2_i:
    cmpq 0(%rbp), %rdi       # i < ni?
    jge .Ls2_done

    xorl %ecx, %ecx          # l = 0

.Ls2_l:
    cmpq 24(%rbp), %rcx      # l < nl?
    jge .Ls2_i_done

    # Accumulate dot product of tmp row i and C column l
    xorl %esi, %esi          # j = 0
    xorpd %xmm0, %xmm0       # sum = 0.0

    # Save l in a register for the inner loop
    movq %rcx, %r10          # r10 = l

.Ls2_j:
    cmpq 8(%rbp), %rsi       # j < nj?
    jge .Ls2_j_done

    # Load tmp[i*nj + j]
    movq %rdi, %rax
    movq 8(%rbp), %rcx       # nj
    imulq %rcx, %rax
    addq %rsi, %rax          # rax = i*nj + j
    movq 32(%rbp), %rcx      # tmp base
    movsd (%rcx, %rax, 8), %xmm1   # tmp[i][j]

    # Load C[j*nl + l]
    movq %rsi, %rax
    movq 24(%rbp), %rcx      # nl
    imulq %rcx, %rax         # rax = j*nl
    addq %r10, %rax          # rax = j*nl + l
    movq 56(%rbp), %rcx      # C base
    movsd (%rcx, %rax, 8), %xmm2   # C[j][l]

    # sum += tmp[i][j] * C[j][l]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $1, %rsi
    jmp .Ls2_j

.Ls2_j_done:
    # D[i*nl+l] = sum + beta * D[i*nl+l]
    movsd 8(%rsp), %xmm3     # beta

    # Load D[i*nl+l]
    movq %rdi, %rax
    movq 24(%rbp), %rcx      # nl
    imulq %rcx, %rax
    addq %r10, %rax          # rax = i*nl + l
    movq 64(%rbp), %rcx      # D base
    movsd (%rcx, %rax, 8), %xmm1   # D[i*nl+l]

    # result = sum + beta * D[i*nl+l]
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0

    # Store to D[i*nl+l]
    movq %rdi, %rax
    movq 24(%rbp), %rcx      # nl
    imulq %rcx, %rax
    addq %r10, %rax          # rax = i*nl + l
    movq 64(%rbp), %rcx      # D base
    movsd %xmm0, (%rcx, %rax, 8)

    addq $1, %rcx
    jmp .Ls2_l

.Ls2_i_done:
    addq $1, %rdi
    jmp .Ls2_i

.Ls2_done:
    # Done

.Lepilogue:
    # Restore stack
    leaq 64(%rsp), %rsp
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
