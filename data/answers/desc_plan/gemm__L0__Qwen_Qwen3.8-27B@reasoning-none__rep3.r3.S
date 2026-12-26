# x86-64, System V ABI
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)

.text
.globl gemm
.type gemm, @function

gemm:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments on entry (rsp is now pointing to saved r15):
    # Original rsp + 0: A
    # Original rsp + 8: B
    # Since we pushed 6 registers (48 bytes), original rsp = current rsp + 48
    # A is at 48(%rsp)
    # B is at 56(%rsp)

    # Register allocation:
    # r12: ni
    # r13: nj
    # r14: nk
    # r15: A base pointer
    # rbp: B base pointer
    # rbx: C base pointer
    # rax: i (outer loop counter)
    # rdx: k (middle loop counter)
    # rcx: temp (j count, offsets)
    # r8:  temp (B_row pointer, counts)
    # r9:  temp (B pointer in inner loop)
    # r10: A_row pointer
    # r11: C_row pointer
    # rsi: C pointer in inner loop
    # rdi: count in inner loop
    # xmm0: alpha
    # xmm1: beta
    # xmm2: alpha * A[i,k] (broadcast)
    # xmm3, xmm4: temps for inner loop

    # Load scalars and pointers
    movq  %rdi, %r12        # r12 = ni
    movq  %rsi, %r13        # r13 = nj
    movq  %rdx, %r14        # r14 = nk
    movq  48(%rsp), %r15    # r15 = A
    movq  56(%rsp), %rbp    # rbp = B
    movq  %r9, %rbx         # rbx = C

    # Load alpha and beta
    movsd (%rcx), %xmm0     # xmm0 = alpha
    movsd (%r8),  %xmm1     # xmm1 = beta

    # Initialize outer loop
    xorl  %eax, %eax        # i = 0

.Louter_loop:
    cmpq  %r12, %rax        # if i >= ni, break
    jae   .Ldone

    # Calculate A_row and C_row base pointers for this i
    # A_row = A + i * nk * 8
    # C_row = C + i * nj * 8
    movq  %rax, %rcx
    imulq %r14, %rcx
    salq  $3, %rcx          # * 8
    addq  %r15, %rcx
    movq  %rcx, %r10        # r10 = A_row

    movq  %rax, %rcx
    imulq %r13, %rcx
    salq  $3, %rcx          # * 8
    addq  %rbx, %rcx
    movq  %rcx, %r11        # r11 = C_row

    # --- Phase 1: Scale C row by beta ---
    # C_row is in r11
    # We process nj elements
    # Vector part: nj/2 iterations
    movq  %r13, %rcx
    sarq  $1, %rcx          # rcx = nj / 2
    movq  %r11, %rdi        # rdi = pointer to start of C row

.Lscale_vec:
    testq %rcx, %rcx
    jz    .Lscale_vec_done

    decq  %rcx
    movupd (%rdi), %xmm2
    mulpd  %xmm1, %xmm2
    movupd %xmm2, (%rdi)
    addq  $16, %rdi
    jmp   .Lscale_vec

.Lscale_vec_done:
    # Scalar tail if nj is odd
    movq  %r13, %rcx
    andq  $1, %rcx
    testq %rcx, %rcx
    jz    .Lscale_done

    # rdi points to the last element
    movsd  (%rdi), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, (%rdi)

.Lscale_done:
    # --- Phase 2: Accumulate ---
    # Initialize k loop
    xorl  %edx, %edx        # k = 0
    movq  %rbp, %r8         # r8 = B_row pointer (starts at B base)

.Lk_loop:
    cmpq  %r14, %rdx        # if k >= nk, break
    jae   .Lk_done

    # Load A[i, k]
    # A[i,k] is at A_row + k*8
    # r10 = A_row, rdx = k
    movsd (%r10, %rdx, 8), %xmm2  # xmm2 = A[i,k]
    mulsd %xmm0, %xmm2             # xmm2 = alpha * A[i,k]
    shufpd $0x11, %xmm2, %xmm2     # broadcast to both lanes

    # B_row pointer is in r8
    # Initialize inner j loop
    # C_row is in r11
    movq  %r13, %rcx
    sarq  $1, %rcx          # rcx = nj / 2 (vector count)
    movq  %r11, %rsi        # rsi = C pointer
    movq  %r8,  %r9         # r9 = B pointer

.Linner_vec:
    testq %rcx, %rcx
    jz    .Linner_vec_done

    decq  %rcx
    movupd (%r9), %xmm3
    mulpd  %xmm2, %xmm3     # xmm3 = B[j..j+1] * (alpha * A[i,k])
    movupd (%rsi), %xmm4
    addpd  %xmm3, %xmm4     # xmm4 = C[j..j+1] + xmm3
    movupd %xmm4, (%rsi)
    addq  $16, %rsi
    addq  $16, %r9
    jmp   .Linner_vec

.Linner_vec_done:
    # Scalar tail if nj is odd
    movq  %r13, %rcx
    andq  $1, %rcx
    testq %rcx, %rcx
    jz    .Linner_done

    movsd  (%r9), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%rsi), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%rsi)

.Linner_done:
    # Update B_row pointer for next k
    # r8 += nj * 8
    movq  %r13, %rcx
    salq  $3, %rcx          # rcx = nj * 8
    addq  %rcx, %r8

    # Increment k
    incq  %rdx
    jmp   .Lk_loop

.Lk_done:
    # Increment i and continue outer loop
    incq  %rax
    jmp   .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size gemm, .-gemm
