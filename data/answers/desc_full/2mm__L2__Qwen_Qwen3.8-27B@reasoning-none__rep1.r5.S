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
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10

    # After 8 pushes (64 bytes), the original stack arguments are:
    # [rsp+64] = return address (pushed by caller)
    # [rsp+72] = B (7th arg)
    # [rsp+80] = C (8th arg)
    # [rsp+88] = D (9th arg)

    # Save B, C, D from the caller's stack
    movq 72(%rsp), %r12    # r12 = B
    movq 80(%rsp), %r13    # r13 = C
    movq 88(%rsp), %r14    # r14 = D

    # Create a proper stack frame for local variables
    # We need to store: ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D
    # That's 4 integers (32 bytes) + 2 doubles (16 bytes) + 5 pointers (40 bytes) = 88 bytes
    # Align to 16 bytes: use 96 bytes
    lea -96(%rsp), %rsp

    # Save all inputs to the stack
    # Layout at new rsp:
    # [rsp+0]  = ni
    # [rsp+8]  = nj
    # [rsp+16] = nk
    # [rsp+24] = nl
    # [rsp+32] = alpha (double)
    # [rsp+40] = beta (double)
    # [rsp+48] = tmp
    # [rsp+56] = A
    # [rsp+64] = B
    # [rsp+72] = C
    # [rsp+80] = D
    # [rsp+88] = padding (to keep 16-byte alignment)

    movq %rdi, 0(%rsp)     # ni
    movq %rsi, 8(%rsp)     # nj
    movq %rdx, 16(%rsp)    # nk
    movq %rcx, 24(%rsp)    # nl
    movsd %xmm0, 32(%rsp)  # alpha
    movsd %xmm1, 40(%rsp)  # beta
    movq %r8,  48(%rsp)    # tmp
    movq %r9,  56(%rsp)    # A
    movq %r12, 64(%rsp)    # B
    movq %r13, 72(%rsp)    # C
    movq %r14, 80(%rsp)    # D

    # Step 1: tmp = alpha * (A * B)
    # For i in 0..ni-1, j in 0..nj-1:
    #   tmp[i*nj+j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]

    movq 0(%rsp), %rdi          # rdi = ni (loop counter i)
    movq $0, %rsi               # j = 0

.Ls1_i:
    movq 0(%rsp), %r15       # ni
    cmpq %r15, %rdi          # i < ni?
    jge .Ls1_done

    # For this i, iterate over j
    xorl %esi, %esi          # j = 0

.Ls1_j:
    movq 8(%rsp), %r15       # nj
    cmpq %r15, %rsi          # j < nj?
    jge .Ls1_i_done

    # Inner k loop: accumulate dot product of row i of A and column j of B
    xorl %edx, %edx          # k = 0
    xorpd %xmm0, %xmm0       # sum = 0.0

    # Precompute A row base element offset: i * nk
    movq %rdi, %rax
    movq 16(%rsp), %rcx      # nk
    imulq %rcx, %rax         # rax = i * nk (element offset)

    # Save j for later use
    movq %rsi, %r11          # r11 = j

.Ls1_k:
    movq 16(%rsp), %r15      # nk
    cmpq %r15, %rdx          # k < nk?
    jge .Ls1_k_done

    # Load A[i*nk + k]
    movq %rdx, %r8
    addq %rax, %r8           # r8 = i*nk + k
    movq 56(%rsp), %rcx      # A base
    movsd (%rcx, %r8, 8), %xmm1   # A[i*nk+k]

    # Load B[k*nj + j]
    movq %rdx, %r8
    movq 8(%rsp), %rcx       # nj
    imulq %rcx, %r8          # r8 = k*nj
    addq %r11, %r8           # r8 = k*nj + j
    movq 64(%rsp), %rcx      # B base
    movsd (%rcx, %r8, 8), %xmm2   # B[k*nj+j]

    # sum += A[i][k] * B[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $1, %rdx
    jmp .Ls1_k

.Ls1_k_done:
    # tmp[i*nj + j] = alpha * sum
    movsd 32(%rsp), %xmm3    # alpha
    mulsd %xmm3, %xmm0       # sum * alpha

    # Store to tmp[i*nj + j]
    movq %rdi, %rax
    movq 8(%rsp), %rcx       # nj
    imulq %rcx, %rax
    addq %r11, %rax          # rax = i*nj + j
    movq 48(%rsp), %rcx      # tmp base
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
    movq 0(%rsp), %r15       # ni
    cmpq %r15, %rdi          # i < ni?
    jge .Ls2_done

    xorl %ecx, %ecx          # l = 0

.Ls2_l:
    movq 24(%rsp), %r15      # nl
    cmpq %r15, %rcx          # l < nl?
    jge .Ls2_i_done

    # Accumulate dot product of tmp row i and C column l
    xorl %esi, %esi          # j = 0
    xorpd %xmm0, %xmm0       # sum = 0.0

    # Save l in a register for the inner loop
    movq %rcx, %r11          # r11 = l

    # Precompute tmp row base: i * nj
    movq %rdi, %rax
    movq 8(%rsp), %rcx       # nj
    imulq %rcx, %rax         # rax = i * nj

.Ls2_j:
    movq 8(%rsp), %r15       # nj
    cmpq %r15, %rsi          # j < nj?
    jge .Ls2_j_done

    # Load tmp[i*nj + j]
    movq %rsi, %r8
    addq %rax, %r8           # r8 = i*nj + j
    movq 48(%rsp), %rcx      # tmp base
    movsd (%rcx, %r8, 8), %xmm1   # tmp[i][j]

    # Load C[j*nl + l]
    movq %rsi, %r8
    movq 24(%rsp), %rcx      # nl
    imulq %rcx, %r8          # r8 = j*nl
    addq %r11, %r8           # r8 = j*nl + l
    movq 72(%rsp), %rcx      # C base
    movsd (%rcx, %r8, 8), %xmm2   # C[j][l]

    # sum += tmp[i][j] * C[j][l]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $1, %rsi
    jmp .Ls2_j

.Ls2_j_done:
    # D[i*nl+l] = sum + beta * D[i*nl+l]
    movsd 40(%rsp), %xmm3    # beta

    # Load D[i*nl+l]
    movq %rdi, %rax
    movq 24(%rsp), %rcx      # nl
    imulq %rcx, %rax
    addq %r11, %rax          # rax = i*nl + l
    movq 80(%rsp), %rcx      # D base
    movsd (%rcx, %rax, 8), %xmm1   # D[i*nl+l]

    # result = sum + beta * D[i*nl+l]
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0

    # Store to D[i*nl+l]
    movq %rdi, %rax
    movq 24(%rsp), %rcx      # nl
    imulq %rcx, %rax
    addq %r11, %rax          # rax = i*nl + l
    movq 80(%rsp), %rcx      # D base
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
    addq $96, %rsp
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
