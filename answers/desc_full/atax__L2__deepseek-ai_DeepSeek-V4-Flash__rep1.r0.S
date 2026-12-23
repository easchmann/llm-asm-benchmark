.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                    # align stack

    # Save m, n
    movq %rdi, %r13                  # r13 = m
    movq %rsi, %r14                  # r14 = n

    # ========== Step 1: tmp = A * x (A is m x n, x is length n) ==========
    # For each i in 0..m-1:
    #   sum = 0
    #   for j in 0..n-1:
    #      sum += A[i*n + j] * x[j]
    #   tmp[i] = sum

    xorl %r12d, %r12d                # i = 0
.Ltmp_loop:
    cmpq %r13, %r12
    jge .Ltmp_done

    vxorpd %ymm0, %ymm0, %ymm0       # vector accumulator for 4 doubles
    vxorpd %ymm1, %ymm1, %ymm1       # second accumulator for 8 doubles? We'll process 4 at a time with ymm

    # Actually use xmm for scalar fallback, but ymm better. We'll use one ymm accumulator and scalar for remainder
    vxorpd %ymm2, %ymm2, %ymm2       # scalar/vector temp? no, just use one

    # compute row pointer
    movq %rdx, %rax                  # rax = A
    imulq %r14, %r12                 # i*n (careful: modifies r12)
    movq %r12, %rbx                  # rbx = i*n (save offset)
    leaq (%rax,%rbx,8), %r15         # r15 = &A[i*n]

    # reset i*n? we need i for later, so restore
    cqto
    xorl %edx, %edx
    movq %rbx, %r12                  # keep offset, but we'll recompute i later
    # Actually simpler: compute row pointer = A + i*n, then loop j

    # We'll do a 4-wide AVX loop if n >= 4, else scalar
    movq %r14, %r10                  # r10 = n
    subq $4, %r10
    jl .Lscalar_tmp                 # if n < 4, skip vector loop

    xorl %r11d, %r11d                # j = 0
    vxorpd %ymm3, %ymm3, %ymm3       # accumulator
.Ltmp_vec:
    cmpq %r11, %r10                  # j <= n-4 ? (since r10 = n-4)
    jg .Ltmp_vec_done
    vmovupd (%r15,%r11,8), %ymm0     # load 4 A
    vmovupd (%rcx,%r11,8), %ymm1     # load 4 x
    vfmadd231pd %ymm1, %ymm0, %ymm3  # acc += A*x
    addq $4, %r11
    jmp .Ltmp_vec
.Ltmp_vec_done:
    # horizontal sum ymm3 -> scalar
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm3, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd %xmm4, %xmm5, %xmm6
    vmovsd %xmm6, %xmm0              # total sum in xmm0 low

    # Now process remaining j = r11 to n-1 scalar
    cmpq %r14, %r11
    jge .Ltmp_store
.Ltmp_scalar_rem:
    movsd (%r15,%r11,8), %xmm1
    movsd (%rcx,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    cmpq %r14, %r11
    jl .Ltmp_scalar_rem
    jmp .Ltmp_store

.Lscalar_tmp:
    # n < 4: pure scalar
    xorl %r11d, %r11d
    xorpd %xmm0, %xmm0
.Ltmp_scalar:
    cmpq %r14, %r11
    jge .Ltmp_store
    movsd (%r15,%r11,8), %xmm1
    movsd (%rcx,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r11
    jmp .Ltmp_scalar

.Ltmp_store:
    movq %r9, %rax                  # tmp base
    # recompute i index for storing: we had saved offset rbx = i*n, but r12 currently contains offset? 
    # We need i = rbx / n. That's cheap: divid but n? Or keep separate counter. Let's keep i in r12.
    # Actually we destroyed r12. Let's fix: we should have kept i separate. 
    # Redesign: use r12 for i, rbx for offset, but we'll recompute i after loop? 
    # Let's patch: We'll store i in r12 before loop, but during loop we did imulq r14,r12, messing up.
    # We'll redo with cleaner: 

    # Actually let's just store tmp[i] using offset rbx/n? Better: we can compute tmp_ptr = tmp + i, and i = rbx/n. 
    # But division is expensive. Let's redo from scratch.

    # Instead, I'll rewrite the tmp loop using a held i counter. 
    # Let me restart the whole function with proper register management.

    # ----------------------------------------------------------------
    # Cleaner version:
    # We'll use r12 = i, r13 = m, r14 = n, rdx=A, rcx=x, r8=y, r9=tmp
    # We'll preserve them.

    xorl %r12d, %r12d                # i = 0
.Ltmp_loop_clean:
    cmpq %r13, %r12
    jge .Ltmp_done_clean

    # compute row offset = i*n
    movq %r12, %rbx
    imulq %r14, %rbx
    leaq (%rdx,%rbx,8), %r15        # row pointer

    # process row i
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator for 4-wide
    vxorpd %ymm1, %ymm1, %ymm1      # scalar accumulator (used in vector loop for remainder)
    movq %r14, %r10                 # n
    subq $4, %r10
    jl .Ltmp_scalar_clean

    xorl %r11d, %r11d               # j = 0
    vxorpd %ymm3, %ymm3, %ymm3
.Ltmp_vec_clean:
    cmpq %r11, %r10                 # j <= n-4 ?
    jg .Ltmp_vec_done_clean
    vmovupd (%r15,%r11,8), %ymm4    # A
    vmovupd (%rcx,%r11,8), %ymm5    # x
    vfmadd231pd %ymm5, %ymm4, %ymm3
    addq $4, %r11
    jmp .Ltmp_vec_clean
.Ltmp_vec_done_clean:
    vextractf128 $1, %ymm3, %xmm6
    vaddpd %xmm3, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm7
    vaddsd %xmm6, %xmm7, %xmm0
    # remainder scalar
    cmpq %r14, %r11
    jge .Ltmp_store_clean
.Ltmp_rem_clean:
    movsd (%r15,%r11,8), %xmm4
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    incq %r11
    cmpq %r14, %r11
    jl .Ltmp_rem_clean
    jmp .Ltmp_store_clean

.Ltmp_scalar_clean:
    # n < 4
    xorl %r11d, %r11d
    xorpd %xmm0, %xmm0
.Ltmp_scalar_loop_clean:
    cmpq %r14, %r11
    jge .Ltmp_store_clean
    movsd (%r15,%r11,8), %xmm4
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    incq %r11
    jmp .Ltmp_scalar_loop_clean

.Ltmp_store_clean:
    movq %r9, %rax
    movsd %xmm0, (%rax,%r12,8)
    incq %r12
    jmp .Ltmp_loop_clean
.Ltmp_done_clean:

    # ========== Step 2: y = A^T * tmp (A^T is n x m, tmp is length m) ==========
    # For j in 0..n-1:
    #   sum = 0
    #   for i in 0..m-1:
    #      sum += A[i*n + j] * tmp[i]
    #   y[j] = sum

    xorl %r12d, %r12d               # j = 0
.Ly_loop:
    cmpq %r14, %r12
    jge .Ly_done

    vxorpd %ymm0, %ymm0, %ymm0      # accumulator
    xorl %r11d, %r11d               # i = 0
    movq %rdx, %r15                 # A base

    # We'll process 4 i's at a time if m >= 4
    movq %r13, %r10
    subq $4, %r10
    jl .Ly_scalar

    vxorpd %ymm3, %ymm3, %ymm3      # vector acc
.Ly_vec:
    cmpq %r11, %r10                 # i <= m-4 ?
    jg .Ly_vec_done
    # Compute A[i*n + j] for 4 i's: indices: i*n+j, (i+1)*n+j, ...
    # We can load contiguous? No, because stride is n, not 1. So we load via gather? 
    # AVX2 has vgatherdpd for doubles. But we can also loop scalar. 
    # Since m is runtime, we'll do scalar loop for simplicity, but we can use unrolled load of 4 with gather.
    # Since we can use AVX2, use vgatherdpd.
    # Pattern: load 4 tmp[i..i+3] into vector, gather 4 A values with base r15, indices i*n+j.
    # However gather needs index vector. We can compute indices each iteration.
    # To keep simple, let's do scalar loop. The spec just needs correctness, not maximal speed.
    # We'll just do scalar double loop.

    # Actually scalar loop is fine. We'll just use scalar for this stage.

.Ly_scalar:
    xorpd %xmm0, %xmm0
    xorl %r11d, %r11d               # i=0
.Ly_scalar_loop:
    cmpq %r13, %r11
    jge .Ly_store
    # A[i*n + j] 
    movq %r11, %rbx
    imulq %r14, %rbx
    addq %r12, %rbx                 # i*n + j
    movsd (%rdx,%rbx,8), %xmm4      # A
    movsd (%r9,%r11,8), %xmm5       # tmp[i]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    incq %r11
    jmp .Ly_scalar_loop

.Ly_store:
    movq %r8, %rax
    movsd %xmm0, (%rax,%r12,8)
    incq %r12
    jmp .Ly_loop
.Ly_done:

    # restore registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
