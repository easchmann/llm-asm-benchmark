.text
.global heat3d
.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# A, B: n x n x n arrays, row-major (k fastest).
# Interior 1 <= i,j,k <= n-2 updated.
# stencil: B = A + 0.125 * (sum_6_neighbors - 6*A)
# Two passes per tstep: A->B, B->A.

# Registers:
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# Callee-saved: rbx, rbp, r12-r15

.align 16
heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp        # tsteps
    movq %rsi, %rbx        # n
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B

    # Precompute n*n and 2*n*n
    movq %rbx, %r14
    imulq %rbx, %r14       # r14 = n*n
    leaq (%r14,%r14), %r15 # r15 = 2*n*n

    # Constants in YMM
    vmovsd .LC_0125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0        # ymm0 = 0.125
    vmovsd .LC_2(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1        # ymm1 = 2.0
    vmovsd .LC_6(%rip), %xmm2
    vbroadcastsd %xmm2, %ymm2        # ymm2 = 6.0

    # Check if vectorization possible (n >= 5 -> interior k >= 3)
    cmpq $5, %rbx
    jl .L_scalar_driver

    # Vector loop counts
    movq %rbx, %rax
    subq $2, %rax            # rax = n-2 (interior k count)
    movq %rax, %r8           # r8 = nk
    xorq %rdx, %rdx
    movq $4, %rcx
    divq %rcx                # rax = nv (vector iters), rdx = nr (remainder)
    movq %rax, %r9           # r9 = nv
    movq %rdx, %r10          # r10 = nr

    testq %r9, %r9
    jz .L_scalar_driver      # no full vectors

.L_tsteps_loop:
    # Pass 1: A -> B
    movq %r12, %rdi
    movq %r13, %rsi
    call .L_pass

    # Pass 2: B -> A
    movq %r13, %rdi
    movq %r12, %rsi
    call .L_pass

    decq %rbp
    jnz .L_tsteps_loop

    jmp .L_epilogue

# ------------------------------------------------------------
# .L_pass: one stencil pass, src in rdi, dst in rsi
# Uses rbx=n, r14=n*n, r15=2*n*n, r8=nk, r9=nv, r10=nr
# Constants in ymm0=0.125, ymm1=2.0, ymm2=6.0
# Clobbers: rax, rcx, rdx, r11, ymm3-ymm15
# ------------------------------------------------------------
.align 16
.L_pass:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # src
    movq %rsi, %r13          # dst
    movq %rbx, %r14
    imulq %rbx, %r14         # n*n
    leaq (%r14,%r14), %r15   # 2*n*n

    # i = 1 .. n-2
    movq $1, %rbp
.L_i_loop:
    cmpq %rbx, %rbp
    jge .L_i_done

    # j = 1 .. n-2
    movq $1, %r11
.L_j_loop:
    cmpq %rbx, %r11
    jge .L_j_done

    # Base element index for (i,j,1): (i*n + j)*n + 1
    movq %rbp, %rax
    imulq %rbx, %rax
    addq %r11, %rax
    imulq %rbx, %rax
    addq $1, %rax
    leaq (%r12,%rax,8), %rdi     # src pointer for k=1
    leaq (%r13,%rax,8), %rsi     # dst pointer for k=1

    # Vector loop over k: nv iterations
    movq %r9, %rcx
    testq %rcx, %rcx
    jz .L_remainder

.L_vec_loop:
    # Load center (4 doubles)
    vmovupd (%rdi), %ymm3

    # k+1 neighbor
    vmovupd 32(%rdi), %ymm4

    # k-1 neighbor
    vmovupd -32(%rdi), %ymm5

    # j+1 neighbor (stride n)
    movq %rbx, %rax
    imulq $8, %rax
    vmovupd (%rdi,%rax,1), %ymm6

    # j-1 neighbor
    negq %rax
    vmovupd (%rdi,%rax,1), %ymm7

    # i+1 neighbor (stride n*n)
    movq %r14, %rax
    imulq $8, %rax
    vmovupd (%rdi,%rax,1), %ymm8

    # i-1 neighbor
    negq %rax
    vmovupd (%rdi,%rax,1), %ymm9

    # Sum 6 neighbors
    vaddpd %ymm4, %ymm5, %ymm10   # k+1 + k-1
    vaddpd %ymm6, %ymm7, %ymm11   # j+1 + j-1
    vaddpd %ymm8, %ymm9, %ymm12   # i+1 + i-1
    vaddpd %ymm10, %ymm11, %ymm10
    vaddpd %ymm12, %ymm10, %ymm10     # ymm10 = sum6

    # 6 * center
    vmulpd %ymm2, %ymm3, %ymm11   # ymm2=6.0

    # Stencil = sum6 - 6*center
    vsubpd %ymm11, %ymm10, %ymm10

    # * 0.125
    vmulpd %ymm0, %ymm10, %ymm10

    # + center
    vaddpd %ymm3, %ymm10, %ymm10

    # Store
    vmovupd %ymm10, (%rsi)

    # Advance 4 elements (32 bytes)
    addq $32, %rdi
    addq $32, %rsi
    decq %rcx
    jnz .L_vec_loop

.L_remainder:
    # Scalar remainder: nr iterations (0..3)
    movq %r10, %rcx
    testq %rcx, %rcx
    jz .L_j_next

.L_scalar_loop:
    vmovsd (%rdi), %xmm3
    vmovsd 8(%rdi), %xmm4
    vmovsd -8(%rdi), %xmm5
    # j+1 neighbor (stride n)
    movq %rbx, %rax
    imulq $8, %rax
    vmovsd (%rdi,%rax,1), %xmm6
    # j-1 neighbor
    negq %rax
    vmovsd (%rdi,%rax,1), %xmm7
    # i+1 neighbor (stride n*n)
    movq %r14, %rax
    imulq $8, %rax
    vmovsd (%rdi,%rax,1), %xmm8
    # i-1 neighbor
    negq %rax
    vmovsd (%rdi,%rax,1), %xmm9

    vaddsd %xmm4, %xmm5, %xmm4
    vaddsd %xmm6, %xmm7, %xmm6
    vaddsd %xmm8, %xmm9, %xmm8
    vaddsd %xmm4, %xmm6, %xmm4
    vaddsd %xmm8, %xmm4, %xmm4     # sum6

    vmulsd %xmm2, %xmm3, %xmm5     # 6*center
    vsubsd %xmm5, %xmm4, %xmm4     # stencil
    vmulsd %xmm0, %xmm4, %xmm4     # *0.125
    vaddsd %xmm3, %xmm4, %xmm4     # +center

    vmovsd %xmm4, (%rsi)

    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jnz .L_scalar_loop

.L_j_next:
    incq %r11
    jmp .L_j_loop

.L_j_done:
    incq %rbp
    jmp .L_i_loop

.L_i_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# ------------------------------------------------------------
# Scalar fallback for n < 5
# ------------------------------------------------------------
.align 16
.L_scalar_driver:
    movq %rbp, %rax          # tsteps
    testq %rax, %rax
    jz .L_epilogue

.L_scalar_tsteps:
    # Pass 1: A->B
    movq %r12, %rdi
    movq %r13, %rsi
    call .L_scalar_pass

    # Pass 2: B->A
    movq %r13, %rdi
    movq %r12, %rsi
    call .L_scalar_pass

    decq %rax
    jnz .L_scalar_tsteps
    jmp .L_epilogue

.align 16
.L_scalar_pass:
    # rdi=src, rsi=dst, rbx=n
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12
    movq %rsi, %r13
    movq %rbx, %r14
    imulq %rbx, %r14         # n*n
    leaq (%r14,%r14), %r15   # 2*n*n

    movq $1, %rbp            # i
.L_si_loop:
    cmpq %rbx, %rbp
    jge .L_si_done
    movq $1, %r10            # j
.L_sj_loop:
    cmpq %rbx, %r10
    jge .L_sj_done
    movq $1, %r11            # k
.L_sk_loop:
    cmpq %rbx, %r11
    jge .L_sk_done

    movq %rbp, %rax
    imulq %rbx, %rax
    addq %r10, %rax
    imulq %rbx, %rax
    addq %r11, %rax
    leaq (%r12,%rax,8), %r8
    leaq (%r13,%rax,8), %r9

    vmovsd (%r8), %xmm0
    vmovsd 8(%r8), %xmm1
    vmovsd -8(%r8), %xmm2
    # j+1 neighbor (stride n)
    movq %rbx, %rax
    imulq $8, %rax
    vmovsd (%r8,%rax,1), %xmm3
    # j-1 neighbor
    negq %rax
    vmovsd (%r8,%rax,1), %xmm4
    # i+1 neighbor (stride n*n)
    movq %r14, %rax
    imulq $8, %rax
    vmovsd (%r8,%rax,1), %xmm5
    # i-1 neighbor
    negq %rax
    vmovsd (%r8,%rax,1), %xmm6

    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm5, %xmm6, %xmm5
    vaddsd %xmm1, %xmm3, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1

    vmovsd .LC_6(%rip), %xmm7
    vmulsd %xmm0, %xmm7, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1

    vmovsd .LC_0125(%rip), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1

    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9)

    incq %r11
    jmp .L_sk_loop
.L_sk_done:
    incq %r10
    jmp .L_sj_loop
.L_sj_done:
    incq %rbp
    jmp .L_si_loop
.L_si_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.align 16
.L_epilogue:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.align 8
.LC_0125: .double 0.125
.LC_2:    .double 2.0
.LC_6:    .double 6.0

.size heat3d, .-heat3d
