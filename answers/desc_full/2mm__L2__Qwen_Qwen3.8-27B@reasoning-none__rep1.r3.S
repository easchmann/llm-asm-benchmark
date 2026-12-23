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

    # After 8 pushes (64 bytes), the original stack arguments are:
    # [rsp+8]  = return address (pushed by caller)
    # [rsp+16] = B (7th arg)
    # [rsp+24] = C (8th arg)
    # [rsp+32] = D (9th arg)
    #
    # Wait, let me recount. The System V calling convention passes the first 6
    # integer/pointer args in registers:
    #   rdi = arg1 (ni)
    #   rsi = arg2 (nj)
    #   rdx = arg3 (nk)
    #   rcx = arg4 (nl)
    #   r8  = arg5 (alpha) -- but alpha is a double, so it's in xmm0
    #   r9  = arg6 (beta)  -- but beta is a double, so it's in xmm1
    #
    # Actually, the calling convention for mixed integer/FP args:
    # Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
    # FP args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5
    #
    # The function signature is:
    # void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    #
    # Args:
    # 1. ni   (long)     -> rdi
    # 2. nj   (long)     -> rsi
    # 3. nk   (long)     -> rdx
    # 4. nl   (long)     -> rcx
    # 5. alpha (double)  -> xmm0
    # 6. beta  (double)  -> xmm1
    # 7. tmp   (double*) -> r8
    # 8. A     (const double*) -> r9
    # 9. B     (const double*) -> [rsp+8] at function entry
    # 10. C    (const double*) -> [rsp+16] at function entry
    # 11. D    (double*)       -> [rsp+24] at function entry
    #
    # So at function entry (before our pushes):
    # [rsp] = return address
    # [rsp+8] = B
    # [rsp+16] = C
    # [rsp+24] = D
    #
    # After 8 pushes, rsp has moved down by 64 bytes.
    # So the original [rsp] is now at [rsp+64].
    # Original [rsp+8] (B) is now at [rsp+72]
    # Original [rsp+16] (C) is now at [rsp+80]
    # Original [rsp+24] (D) is now at [rsp+88]

    # Save B, C, D from the caller's stack
    movq 72(%rsp), %r12    # B
    movq 80(%rsp), %r13    # C
    movq 88(%rsp), %r14    # D

    # Save sizes to local registers
    movq %rdi, %r15    # ni
    movq %rsi, %rbx    # nj
    movq %rdx, %rcx    # nk
    # rcx was nl, now we use rcx for nk. Save nl elsewhere.
    # Let me redo the register allocation more carefully.
    #
    # We have these callee-saved registers available: r12-r15, rbp, rbx
    # And r10, r11 which we also pushed.
    #
    # Let's assign:
    # r15 = ni
    # rbx = nj
    # r12 = nk
    # r13 = nl
    # r14 = tmp
    # r10 = A
    # r11 = B
    # r12 = C (wait, conflict)
    #
    # Let me reassign:
    # r15 = ni
    # rbx = nj
    # r12 = nk
    # r13 = nl
    # r14 = tmp
    # r10 = A
    # r11 = B
    # rbp = C
    # r9 = D (r9 is caller-saved, but we can save it)
    
    # Actually, let's just save everything to the stack for clarity.
    # Create a proper stack frame.
    
    leaq -104(%rsp), %rsp   # 104 bytes for local vars + alignment
    
    # Save values to stack
    movq %rdi, 0(%rsp)     # ni
    movq %rsi, 8(%rsp)     # nj
    movq %rdx, 16(%rsp)    # nk
    # rcx was nl, but we overwrote it. Let me fix this.
    
    # Let me restart the register saving properly.
    
    addq $104, %rsp        # undo the subq, let's do it properly
    
    # Save original stack args first
    movq 72(%rsp), %r12    # B
    movq 80(%rsp), %r13    # C
    movq 88(%rsp), %r14    # D
    
    # Now save all inputs
    leaq -128(%rsp), %rsp
    # rsp is now at offset -128 from original after pushes
    # Layout:
    # [rsp+0]  = ni
    # [rsp+8]  = nj
    # [rsp+16] = nk
    # [rsp+24] = nl
    # [rsp+32] = alpha
    # [rsp+40] = beta
    # [rsp+48] = tmp
    # [rsp+56] = A
    # [rsp+64] = B
    # [rsp+72] = C
    # [rsp+80] = D
    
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
    
    xorl %edi, %edi          # i = 0

.Ls1_i:
    cmpq 0(%rsp), %rdi       # i < ni?
    jge .Ls1_done

    xorl %esi, %esi          # j = 0

.Ls1_j:
    cmpq 8(%rsp), %rsi       # j < nj?
    jge .Ls1_i_done

    # Inner k loop: accumulate dot product of row i of A and column j of B
    xorl %edx, %edx          # k = 0
    xorpd %xmm0, %xmm0       # sum = 0.0

    # Precompute A row base element offset: i * nk
    movq %rdi, %rax
    movq 16(%rsp), %rcx      # nk
    imulq %rcx, %rax         # rax = i * nk (element offset)

.Ls1_k:
    cmpq 16(%rsp), %rdx      # k < nk?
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
    addq %rsi, %r8           # r8 = k*nj + j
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
    addq %rsi, %rax          # rax = i*nj + j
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
    cmpq 0(%rsp), %rdi       # i < ni?
    jge .Ls2_done

    xorl %ecx, %ecx          # l = 0

.Ls2_l:
    cmpq 24(%rsp), %rcx      # l < nl?
    jge .Ls2_i_done

    # Accumulate dot product of tmp row i and C column l
    xorl %esi, %esi          # j = 0
    xorpd %xmm0, %xmm0       # sum = 0.0

    # Save l in a register for the inner loop
    movq %rcx, %r10          # r10 = l

.Ls2_j:
    cmpq 8(%rsp), %rsi       # j < nj?
    jge .Ls2_j_done

    # Load tmp[i*nj + j]
    movq %rdi, %rax
    movq 8(%rsp), %rcx       # nj
    imulq %rcx, %rax
    addq %rsi, %rax          # rax = i*nj + j
    movq 48(%rsp), %rcx      # tmp base
    movsd (%rcx, %rax, 8), %xmm1   # tmp[i][j]

    # Load C[j*nl + l]
    movq %rsi, %rax
    movq 24(%rsp), %rcx      # nl
    imulq %rcx, %rax         # rax = j*nl
    addq %r10, %rax          # rax = j*nl + l
    movq 72(%rsp), %rcx      # C base
    movsd (%rcx, %rax, 8), %xmm2   # C[j][l]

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
    addq %r10, %rax          # rax = i*nl + l
    movq 80(%rsp), %rcx      # D base
    movsd (%rcx, %rax, 8), %xmm1   # D[i*nl+l]

    # result = sum + beta * D[i*nl+l]
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0

    # Store to D[i*nl+l]
    movq %rdi, %rax
    movq 24(%rsp), %rcx      # nl
    imulq %rcx, %rax
    addq %r10, %rax          # rax = i*nl + l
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
    addq $128, %rsp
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
