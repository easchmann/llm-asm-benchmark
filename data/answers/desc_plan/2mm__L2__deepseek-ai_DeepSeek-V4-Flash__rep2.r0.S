.globl mm2
.text

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Load non‑sse arguments into callee‑saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # tmp
    movq %r9, %r11           # A
    movq 8(%rsp), %r9        # B   (after shifting by push/sub)
    movq 16(%rsp), %r10      # C
    movq 24(%rsp), %rax      # D

    # Phase 1: tmp = alpha * A * B  (ni × nj)
    #
    # for i in [0, ni):
    #   for j in [0, nj):
    #     sum = 0 for k in [0,nk)
    #     tmp[i*nj+j] = alpha * sum

    movq %r12, %rdi
    testq %rdi, %rdi
    jle .phase2

    xorq %rcx, %rcx          # i = 0
.L_loop_i1:
    movq %r13, %r8
    testq %r8, %r8
    jle .L_next_i1

    movq %r11, %rsi          # pA = A + i*nk*8
    imulq %r14, %rsi
    leaq (%r11,%rsi,8), %rsi

    movq %r13, %r10
    leaq (%rbx,%rcx,8), %rdx # pTmp = tmp + i*nj*8
    shlq $3, %r10            # nj*8

    xorq %r8, %r8            # j = 0
.L_loop_j1:
    # scalar dot product with potential vector part
    movq %r14, %r9           # nk
    testq %r9, %r9
    jle .L_finish_store1

    xorpd %xmm2, %xmm2       # sum (scalar accumulator)

    movq %rsi, %rdi          # runA
    movq %r8, %rax
    imulq $8, %rax
    addq %r9, %rax           # maybe not used directly

    movq %r9, %r10
    sarq $2, %r10            # nk/4
    je .L_tail1_2

    # 4‑wide vector loop
    .align 16
.L_vec1:
    vmovupd (%rdi), %ymm3
    movq %r8, %r11
    imulq %r13, %r11
    leaq (%r9,%r11,8), %r11  # B + (k)*nj + j   (stored address)
    vmovupd (%r11), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $32, %rdi
    addq $32, %r11
    decq %r10
    jne .L_vec1

    # reduce ymm2 to scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd %xmm2, %xmm2, %xmm5   # keep in xmm5 for scalar add

    # tail up to 3 elements
    movq %r9, %r10
    andq $3, %r10
    je .L_finish_store1

    addq $32, %rdi
    addq $32, %r11

.L_tail1_2:
    xorps %xmm2, %xmm2
.L_tail1:
    movsd (%rdi), %xmm3
    movq %r8, %r11
    imulq %r13, %r11
    leaq (%r9,%r11,8), %r11
    movsd (%r11), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rdi
    addq $8, %r11
    decq %r10
    jnz .L_tail1

.L_finish_store1:
    # multiply by alpha and store
    mulsd %xmm0, %xmm2
    movq %r8, %r10
    leaq (%rbx,%rcx,8), %r11
    shlq $3, %r10
    movsd %xmm2, (%rdx,%r8,8)

    incq %r8
    cmpq %r13, %r8
    jl .L_loop_j1

.L_next_i1:
    incq %rcx
    cmpq %r12, %rcx
    jl .L_loop_i1

.phase2:
    # Phase 2: D = tmp * C + beta * D   (ni × nl)
    #
    # for i in [0, ni):
    #   for l in [0, nl):
    #     sum = Σ_j tmp[i*nj+j] * C[j*nl+l]
    #     D[i*nl+l] = sum + beta * oldD[i*nl+l]

    movq %r12, %rdi
    testq %rdi, %rdi
    jle .end

    xorq %rcx, %rcx          # i = 0
.L_loop_i2:
    movq %r15, %r8
    testq %r8, %r8
    jle .L_next_i2

    movq %rbx, %rsi          # rowTmp = tmp + i*nj*8
    imulq %r13, %rsi
    leaq (%rbx,%rsi,8), %rsi

    movq %r15, %r10
    shlq $3, %r10            # nl*8
    movq %r10, %r9

    movq %rax, %rdi          # rowD = D + i*nl*8
    imulq %r15, %rdi
    leaq (%rax,%rdi,8), %rdi

    xorq %r8, %r8            # l = 0
.L_loop_l:
    # compute dot product over j
    movq %r13, %r11
    testq %r11, %r11
    jle .L_store_d

    # scalar dot over j (since inner j loop for each l is small and stride-heavy)
    xorpd %xmm2, %xmm2

    movq %rsi, %r10          # pTmp
    movq %r8, %r9
    imulq $8, %r9
    addq %r9, %r10           # pTmp + j*8? No — see below

    # For each j: pTmp = tmp + i*nj + j
    #              pC   = C + j*nl + l
    # We iterate j from 0 to nj-1
    
    xorq %r9, %r9            # j = 0
.L_inner_j:
    movq %rsi, %rdx
    addq %r9, %rdx           # pTmp = tmp + i*nj + j
    movsd (%rdx), %xmm3
    # pC = C + j*nl + l
    movq %r8, %rax
    imulq %r15, %rax
    leaq (%r10,%rax,8), %r11 # but r10 already has the base? easier: compute fresh
    movq %r9, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %r11  # C + l + j*nl
    movsd (%r11), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %r9
    cmpq %r13, %r9
    jl .L_inner_j

.L_store_d:
    # sum is in xmm2
    # D[i][l] = sum + beta * oldD
    movq %rdi, %rax
    addq (%rdi), %r8         # offset = l*8
    movsd (%rdi,%r8,8), %xmm3  # old D value
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rdi,%r8,8)

    incq %r8
    cmpq %r15, %r8
    jl .L_loop_l

.L_next_i2:
    incq %rcx
    cmpq %r12, %rcx
    jl .L_loop_i2

.end:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
