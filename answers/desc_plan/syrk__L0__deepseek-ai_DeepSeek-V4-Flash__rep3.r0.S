.text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# RDI=n, RSI=m, XMM0=alpha, XMM1=beta, RDX=C, RCX=A

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = m
    movq %rdx, %r14          # r14 = C base
    movq %rcx, %r15          # r15 = A base

    # Broadcast beta and alpha
    vbroadcastsd %xmm1, %ymm2   # ymm2 = [beta, beta, beta, beta]
    vbroadcastsd %xmm0, %ymm3   # ymm3 = [alpha, alpha, alpha, alpha]

    # Outer loop over i
    xorq %r8, %r8              # i = 0
.Louter:
    cmpq %r12, %r8
    jge .Ldone

    # Compute row base pointers
    movq %r8, %rax
    imulq %r12, %rax           # rax = i*n
    leaq (%r14,%rax,8), %rbx   # rbx = C + i*n*8 (C row start)
    
    movq %r8, %rax
    imulq %r13, %rax           # rax = i*m
    leaq (%r15,%rax,8), %r10   # r10 = A + i*m*8 (A[i] row start)

    # Beta scaling loop: for j = 0..i, C[i*n+j] *= beta
    xorq %r9, %r9              # j = 0
.Lbeta_scalar:
    cmpq %r8, %r9
    jg .Lscaling_done

    # Vectorized beta scaling if enough elements left (j+3 <= i)
    leaq 3(%r9), %rax
    cmpq %r8, %rax
    jg .Lbeta_scalar_step

    vmovupd (%rbx,%r9,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%r9,8)
    addq $4, %r9
    jmp .Lbeta_scalar

.Lbeta_scalar_step:
    # Scalar beta
    movsd (%rbx,%r9,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%rbx,%r9,8)
    incq %r9
    jmp .Lbeta_scalar

.Lscaling_done:

    # Main k-loop
    xorq %r11, %r11            # k = 0
.Lkloop:
    cmpq %r13, %r11
    jge .Lnext_i

    # Load scalar A[i*m + k] and multiply by alpha
    movsd (%r10,%r11,8), %xmm4
    mulsd %xmm0, %xmm4         # xmm4 = alpha * A[i*m+k]
    vbroadcastsd %xmm4, %ymm5  # ymm5 = [alpha*Aik, ...]

    # Inner j loop
    xorq %r9, %r9              # j = 0
.Ljloop:
    cmpq %r8, %r9
    jg .Lnext_k

    # Vectorized if j+3 <= i
    leaq 3(%r9), %rax
    cmpq %r8, %rax
    jg .Lj_scalar

    # Load 4 C values
    vmovupd (%rbx,%r9,8), %ymm4
    # Compute address of A[j*m+k]
    movq %r9, %rax
    imulq %r13, %rax
    addq %r11, %rax
    # Load 4 A values from row j (need to compute address from base)
    # Since A[j*m+k] for j..j+3: each row is m apart, so we need strided loads.
    # But we can load individually since j increments by 1, not by 4 in memory.
    # Use unaligned scalar loads for each j, then build a vector.
    # Simpler: loop scalar for correct logic.
    # Let's do scalar for inner j to avoid stride complexity.
    
    # Scalar inner update
    movq %r9, %rax
    imulq %r13, %rax
    addq %r11, %rax            # rax = j*m + k
    movsd (%r15,%rax,8), %xmm4 # load A[j*m+k]
    mulsd %xmm5, %xmm4         # alpha*Aik * Ajk
    movsd (%rbx,%r9,8), %xmm6  # load C
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rbx,%r9,8)
    incq %r9
    jmp .Ljloop

.Lj_scalar:
    movq %r9, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd (%r15,%rax,8), %xmm4
    mulsd %xmm5, %xmm4
    movsd (%rbx,%r9,8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rbx,%r9,8)
    incq %r9
    jmp .Ljloop

.Lnext_k:
    incq %r11
    jmp .Lkloop

.Lnext_i:
    incq %r8
    jmp .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret
