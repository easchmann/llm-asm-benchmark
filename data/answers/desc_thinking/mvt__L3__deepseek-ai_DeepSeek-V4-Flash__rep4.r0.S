.globl mvt
mvt:
    # x86-64 System V: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # We'll use vzeroupper at end after using AVX possibly.

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # align stack

    movq %rdi, %r15            # n
    movq %rsi, %r12            # x1
    movq %rdx, %r13            # x2
    movq %rcx, %r14            # y_1
    movq %r8, %rbx             # y_2
    movq %r9, %rbp             # A

    # If n >= 4 and aligned, we can use unrolled loops with 4 doubles.
    # We'll first check n >= 4.
    cmpq $4, %r15
    jl .Lscalar

    # Outer loop over i = 0 .. n-1
    xorl %r10d, %r10d          # i = 0
.Louter_avx:
    # ---- Compute x1[i] += sum_j A[i*n + j] * y_1[j]
    # Load y1 into vector for operations.
    # We'll do 4-at-a-time along j.
    xorl %r11d, %r11d          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0 # acc for i-th row
    movq %r14, %rax            # pointer to y_1
.Linner1_avx:
    cmpq %r15, %r11
    jge .Linner1_done

    # Ensure we have at least 4 elements left
    movq %r15, %rcx
    subq %r11, %rcx            # remaining count
    cmpq $4, %rcx
    jl .Linner1_scalar

    # process 4 doubles
    movq %r9, %rdx
    imulq %r15, %r10
    addq %r11, %rdx            # ptr = A + i*n + j
    # Actually above: rdx = A + i*n + j
    vmovupd (%rdx), %ymm1      # A[i*n + j .. j+3]
    vmovupd (%rax), %ymm2      # y_1[j .. j+3]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r11
    addq $32, %rax             # y_1 ptr += 4
    jmp .Linner1_avx

.Linner1_scalar:
    # scalar tail for row i
    movq %r9, %rdx
    imulq %r15, %r10
    addq %r11, %rdx
.Lscalar_loop1:
    cmpq %r15, %r11
    jge .Linner1_done
    vmovsd (%rdx), %xmm1
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    incq %rdx
    addq $8, %rax
    jmp .Lscalar_loop1

.Linner1_done:
    vmovupd %ymm0, %ymm1
    addpd (%r12,%r10,8), %xmm1  # low 2
    vextractf128 $1, %ymm0, %xmm2
    addpd 16(%r12,%r10,8), %xmm2 # high 2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%r10,8)

    # ---- Compute x2[i] += sum_j A[j*n + i] * y_2[j]   (A transposed)
    xorl %r11d, %r11d
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbx, %rax            # y_2
.Linner2_avx:
    cmpq %r15, %r11
    jge .Linner2_done

    movq %r15, %rcx
    subq %r11, %rcx
    cmpq $4, %rcx
    jl .Linner2_scalar

    # ptr = A + j*n + i
    movq %r9, %rdx
    imulq %r15, %r11
    addq %r10, %rdx
    vmovupd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r11
    addq $32, %rax
    jmp .Linner2_avx

.Linner2_scalar:
    movq %r9, %rdx
    imulq %r15, %r11
    addq %r10, %rdx
.Lscalar_loop2:
    cmpq %r15, %r11
    jge .Linner2_done
    vmovsd (%rdx), %xmm1
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    addq %r15, %rdx    # row step
    addq $8, %rax
    jmp .Lscalar_loop2

.Linner2_done:
    vmovupd %ymm0, %ymm1
    addpd (%r13,%r10,8), %xmm1
    vextractf128 $1, %ymm0, %xmm2
    addpd 16(%r13,%r10,8), %xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)

    incq %r10
    cmpq %r15, %r10
    jl .Louter_avx
    jmp .Ldone

.Lscalar:
    # simple scalar loops: n < 4
    xorl %r10d, %r10d
.Louter_scalar_i:
    # x1[i] and x2[i]
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r11d, %r11d
.Lloop1_s:
    cmpq %r15, %r11
    jge .Lloop1_end
    movq %r9, %rdx
    imulq %r15, %r10
    addq %r11, %rdx
    vmovsd (%rdx), %xmm1
    vmovsd (%r14,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    jmp .Lloop1_s
.Lloop1_end:
    vaddsd (%r12,%r10,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%r10,8)

    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r11d, %r11d
.Lloop2_s:
    cmpq %r15, %r11
    jge .Lloop2_end
    movq %r9, %rdx
    imulq %r15, %r11
    addq %r10, %rdx
    vmovsd (%rdx), %xmm1
    vmovsd (%rbx,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    jmp .Lloop2_s
.Lloop2_end:
    vaddsd (%r13,%r10,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%r10,8)

    incq %r10
    cmpq %r15, %r10
    jl .Louter_scalar_i

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
