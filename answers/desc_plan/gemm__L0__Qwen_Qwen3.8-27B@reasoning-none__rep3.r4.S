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

    # At this point, rsp has been decreased by 48 bytes (6 pushes of 8 bytes each).
    # The stack arguments (A and B) are at the original rsp, which is now rsp + 48.
    # A is at rsp + 48
    # B is at rsp + 56

    # Load arguments into callee-saved registers and other useful registers
    movq %rdi, %r12        # r12 = ni
    movq %rsi, %r13        # r13 = nj
    movq %rdx, %r14        # r14 = nk
    
    # Load pointers
    movq 48(%rsp), %r15    # r15 = A (const double *)
    movq 56(%rsp), %rbp    # rbp = B (const double *)
    movq %r9, %rbx         # rbx = C (double *)

    # Load alpha and beta into XMM registers
    # alpha is passed in memory at the address in rcx
    # beta is passed in memory at the address in r8
    movsd (%rcx), %xmm0    # xmm0 = alpha
    movsd (%r8), %xmm1     # xmm1 = beta

    # Outer loop: i from 0 to ni-1
    xorq %rax, %rax        # rax = i = 0

.Louter_loop:
    cmpq %r12, %rax        # if i >= ni, exit
    jge .Ldone_outer

    # Calculate base pointers for row i
    # A_row = A + i * nk * 8
    movq %rax, %rcx
    imulq %r14, %rcx       # rcx = i * nk
    salq $3, %rcx          # rcx = i * nk * 8
    leaq (%r15, %rcx), %r10 # r10 = A_row pointer (r10 is callee-saved, but we haven't saved it, wait. Let's use r10? No, r10 is caller saved. But we can use it. Actually, let's stick to saved regs or use rax/rcx for pointers if possible. r10 is fine if we don't clobber it, but standard SysV says r10-r11 are caller saved. We can use them safely as long as we don't expect them to be preserved. However, we should prefer r12-r15 and rbx/rbp which we already saved. Let's use r10 and r11 as temporaries, they are volatile.)
    
    # C_row = C + i * nj * 8
    movq %rax, %rcx
    imulq %r13, %rcx       # rcx = i * nj
    salq $3, %rcx          # rcx = i * nj * 8
    leaq (%rbx, %rcx), %r11 # r11 = C_row pointer

    # --- Phase 1: Scale C row by beta ---
    # C_row is in r11
    # We need to multiply each element C[i*nj+j] by beta
    # Vector loop for nj/2 elements
    movq %r13, %rcx
    sarq $1, %rcx          # rcx = nj / 2
    leaq (%r11), %rdi      # rdi = current C pointer

.Lscale_vec_loop:
    testq %rcx, %rcx
    jz .Lscale_vec_done

    decq %rcx
    movupd (%rdi), %xmm2
    mulpd %xmm1, %xmm2     # xmm2 = C[j..j+1] * beta
    movupd %xmm2, (%rdi)
    addq $16, %rdi
    jmp .Lscale_vec_loop

.Lscale_vec_done:
    # Scalar tail if nj is odd
    testq %r13, %r13
    jz .Lscale_done
    movq %r13, %rcx
    andq $1, %rcx
    testq %rcx, %rcx
    jz .Lscale_done

    # rdi points to the last element
    movsd (%rdi), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rdi)

.Lscale_done:

    # --- Phase 2: Accumulate alpha * A[i,k] * B[k,j] ---
    # Loop k from 0 to nk-1
    xorq %rdx, %rdx        # rdx = k = 0

.Lk_loop:
    cmpq %r14, %rdx        # if k >= nk, exit k loop
    jge .Lk_done

    # Load A[i,k] and multiply by alpha
    # A[i,k] is at A_row + k * 8
    movsd (%r10, %rdx, 8), %xmm2 # xmm2 = A[i,k]
    mulsd %xmm0, %xmm2             # xmm2 = alpha * A[i,k]
    shufpd $0x11, %xmm2, %xmm2     # broadcast xmm2 to both lanes

    # B_row = B + k * nj * 8
    movq %rdx, %rcx
    imulq %r13, %rcx       # rcx = k * nj
    salq $3, %rcx          # rcx = k * nj * 8
    leaq (%rbp, %rcx), %r8 # r8 = B_row pointer

    # Inner loop j: C[i*nj+j] += B[k*nj+j] * (alpha * A[i,k])
    # Vector loop for nj/2 elements
    movq %r13, %rcx
    sarq $1, %rcx          # rcx = nj / 2
    leaq (%r11), %rsi      # rsi = C pointer
    leaq (%r8), %r9        # r9 = B pointer

.Linner_vec_loop:
    testq %rcx, %rcx
    jz .Linner_vec_done

    decq %rcx
    movupd (%r9), %xmm3
    mulpd %xmm2, %xmm3     # xmm3 = B[j..j+1] * (alpha * A[i,k])
    movupd (%rsi), %xmm4
    addpd %xmm3, %xmm4     # xmm4 = C[j..j+1] + xmm3
    movupd %xmm4, (%rsi)
    addq $16, %rsi
    addq $16, %r9
    jmp .Linner_vec_loop

.Linner_vec_done:
    # Scalar tail if nj is odd
    movq %r13, %rcx
    andq $1, %rcx
    testq %rcx, %rcx
    jz .Linner_done

    # rsi and r9 point to the last element
    movsd (%r9), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rsi), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rsi)

.Linner_done:

    # Increment k
    incq %rdx
    jmp .Lk_loop

.Lk_done:
    # Increment i
    incq %rax
    jmp .Louter_loop

.Ldone_outer:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
