    .text
    .globl gemm
    .type gemm, @function
gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers where needed
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

    # Save alpha and beta in xmm registers (they are already there)
    # No need to move them since they are in xmm0, xmm1 and we won't clobber them.

    # We'll use:
    # rbx = i
    # rbp = nj (save it since we need it for address calculations)
    # r15 = nk
    # r12 = pointer to current row of A
    # r13 = pointer to current row of C
    # r14 = pointer into B (running)

    movq %rsi, %rbp          # rbp = nj
    movq %rdx, %r15          # r15 = nk

    # Initialize i = 0
    xorq %rbx, %rbx

.Li_loop:
    cmpq %rdi, %rbx
    jge .Ldone

    # Compute row pointers
    # r13 = C + i*nj*8
    movq %rbx, %rax
    imulq %rbp, %rax          # rax = i*nj
    leaq (%rcx,%rax,8), %r13  # r13 = C + i*nj*8

    # r12 = A + i*nk*8
    movq %rbx, %rax
    imulq %r15, %rax          # rax = i*nk
    leaq (%r8,%rax,8), %r12   # r12 = A + i*nk*8

    # Phase A: scale C row by beta
    xorq %rsi, %rsi           # j = 0
    movq %r13, %rdx           # copy pointer to C row

    # Vectorized part: process 4 at a time
    movq %rbp, %rax
    shrq $2, %rax             # number of full vector iterations
    testq %rax, %rax
    je .Lscale_tail
    vbroadcastsd %xmm1, %ymm2 # broadcast beta

.Lscale_vec:
    cmpq %rsi, %rbp
    jle .Lscale_done
    # Check if at least 4 elements
    leaq 4(%rsi), %r10
    cmpq %r10, %rbp
    jl .Lscale_tail

    vmovupd (%rdx), %ymm3     # load 4 C values
    vmulpd %ymm2, %ymm3, %ymm3 # multiply by beta
    vmovupd %ymm3, (%rdx)     # store back
    addq $32, %rdx
    addq $4, %rsi
    cmpq %rsi, %rbp
    jg .Lscale_vec
    jmp .Lscale_done

.Lscale_tail:
    # Scalar remainder
    cmpq %rsi, %rbp
    jle .Lscale_done
.Lscale_scalar:
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rdx)
    addq $8, %rdx
    incq %rsi
    cmpq %rsi, %rbp
    jg .Lscale_scalar

.Lscale_done:
    # Phase B: k loop
    xorq %r12, %r12           # k = 0
    movq %r9, %r14            # ptr_B = B

.Lk_loop:
    cmpq %r15, %r12
    jge .Lnext_i

    # Load alpha * A[i*nk+k]
    movsd (%r12), %xmm2       # A[i*nk+k]
    mulsd %xmm0, %xmm2        # alpha * A[i*nk+k]
    vbroadcastsd %xmm2, %ymm2 # broadcast to ymm

    # Inner j loop: update C row
    xorq %rsi, %rsi           # j = 0
    movq %r13, %rdx           # ptr_C = C row base

    # Vectorized part
    movq %rbp, %rax
    shrq $2, %rax
    testq %rax, %rax
    je .Lupdate_tail

.Lupdate_vec:
    cmpq %rsi, %rbp
    jle .Lupdate_done
    leaq 4(%rsi), %r10
    cmpq %r10, %rbp
    jl .Lupdate_tail

    vmovupd (%r14), %ymm3     # load B[k*nj+j]
    vmulpd %ymm2, %ymm3, %ymm3 # * alpha*A[i,k]
    vmovupd (%rdx), %ymm4     # load C[i*nj+j]
    vaddpd %ymm3, %ymm4, %ymm4 # add
    vmovupd %ymm4, (%rdx)     # store
    addq $32, %rdx
    addq $32, %r14
    addq $4, %rsi
    cmpq %rsi, %rbp
    jg .Lupdate_vec
    jmp .Lupdate_done

.Lupdate_tail:
    # Scalar remainder
    cmpq %rsi, %rbp
    jle .Lupdate_done
.Lupdate_scalar:
    movsd (%r14), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%rdx), %xmm3
    movsd %xmm3, (%rdx)
    addq $8, %rdx
    addq $8, %r14
    incq %rsi
    cmpq %rsi, %rbp
    jg .Lupdate_scalar

.Lupdate_done:
    # Move to next k: advance B pointer by nj*8
    movq %rbp, %rax
    leaq (%rax,%rax,8), %rax  # rax = nj*8, but careful: this is wrong! Should be nj*8.
    # Actually need: add nj*8. nj is in rbp. So:
    # shlq $3, %rbp? No, we can't modify nj.
    # Better: compute nj*8 using imul on rbp.
    movq %rbp, %rax
    shlq $3, %rax              # rax = nj*8
    addq %rax, %r14            # ptr_B += nj*8

    incq %r12                  # k++
    jmp .Lk_loop

.Lnext_i:
    incq %rbx                  # i++
    jmp .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size gemm, .-gemm
