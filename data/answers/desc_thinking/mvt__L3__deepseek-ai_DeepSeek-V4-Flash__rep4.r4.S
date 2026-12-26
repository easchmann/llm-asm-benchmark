.globl mvt
mvt:
    # x86-64 System V: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # align stack to 16 bytes

    movq %rdi, %r15            # n
    movq %rsi, %r12            # x1
    movq %rdx, %r13            # x2
    movq %rcx, %r14            # y_1
    movq %r8, %rbx             # y_2
    movq %r9, %rbp             # A

    cmpq $4, %r15
    jl .Lscalar

    # Outer loop over i = 0 .. n-1
    xorl %r10d, %r10d          # i = 0
.Louter_avx:
    # ---- Compute x1[i] += sum_j A[i*n + j] * y_1[j]
    xorl %r11d, %r11d          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0 # acc for row i
    movq %r14, %rax            # ptr to y_1

    # Compute base = A + i*n (in doubles)
    movq %r15, %rcx
    imulq %r10, %rcx
    shlq $3, %rcx              # multiply by 8 for byte offset
    leaq (%rbp,%rcx), %rdx     # rdx = A + i*n*8 (double pointer)

.Linner1_avx:
    cmpq %r15, %r11
    jge .Linner1_done

    movq %r15, %rsi
    subq %r11, %rsi
    cmpq $4, %rsi
    jl .Linner1_scalar_tail

    # rsi = A + (i*n + j)*8
    movq %r15, %rsi
    imulq %r10, %rsi
    addq %r11, %rsi
    shlq $3, %rsi
    leaq (%rbp,%rsi), %rsi     # rsi = &A[i*n + j]

    vmovupd (%rsi), %ymm1      # A[i*n+j .. j+3]
    vmovupd (%rax), %ymm2      # y_1[j .. j+3]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r11
    addq $32, %rax
    jmp .Linner1_avx

.Linner1_scalar_tail:
    # Scalar tail for row i
    # rsi = A + (i*n + j)*8
    movq %r15, %rsi
    imulq %r10, %rsi
    addq %r11, %rsi
    shlq $3, %rsi
    leaq (%rbp,%rsi), %rsi     # rsi = &A[i*n + j]

    vzeroupper
.Lscalar_loop1_tail:
    cmpq %r15, %r11
    jge .Linner1_done
    vmovsd (%rsi), %xmm1
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    addq $8, %rsi
    addq $8, %rax
    jmp .Lscalar_loop1_tail

.Linner1_done:
    # Add accumulated result to x1[i] (only first n elements)
    # We must not write beyond x1[i]
    vzeroupper
    # If we had vector accumulation, we need to reduce to scalar here
    # Since we used ymm0, reduce to xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vzeroupper
    # Now xmm0 has sum of 4 doubles, but we might have more leftover in scalar path.
    # Actually we already added scalar tails to ymm0, so we need to sum all 4 lanes.
    # Simpler: extract each lane and add.
    vmovapd %xmm0, %xmm1
    vpshufd $0x4e, %xmm1, %xmm2   # swap high/low
    vaddsd %xmm2, %xmm1, %xmm1
    vpshufd $0x55, %xmm1, %xmm2   # swap 0 and 1? not needed, just add lane1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    # Now xmm1 contains sum of all 4 doubles
    vaddsd (%r12,%r10,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r12,%r10,8)

    # ---- Compute x2[i] += sum_j A[j*n + i] * y_2[j]   (A transposed)
    xorl %r11d, %r11d
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbx, %rax            # ptr to y_2

.Linner2_avx:
    cmpq %r15, %r11
    jge .Linner2_done

    movq %r15, %rsi
    subq %r11, %rsi
    cmpq $4, %rsi
    jl .Linner2_scalar_tail

    # rsi = A + (j*n + i)*8
    movq %r15, %rsi
    imulq %r11, %rsi
    addq %r10, %rsi
    shlq $3, %rsi
    leaq (%rbp,%rsi), %rsi     # rsi = &A[j*n + i]

    vmovupd (%rsi), %ymm1      # A[j*n+i .. j*n+i+3]
    vmovupd (%rax), %ymm2      # y_2[j .. j+3]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r11
    addq $32, %rax
    jmp .Linner2_avx

.Linner2_scalar_tail:
    # Scalar tail for column i
    movq %r15, %rsi
    imulq %r11, %rsi
    addq %r10, %rsi
    shlq $3, %rsi
    leaq (%rbp,%rsi), %rsi     # rsi = &A[j*n + i]

    vzeroupper
.Lscalar_loop2_tail:
    cmpq %r15, %r11
    jge .Linner2_done
    vmovsd (%rsi), %xmm1
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    addq %r15, %rsi
    addq $8, %rax
    jmp .Lscalar_loop2_tail

.Linner2_done:
    vzeroupper
    # Reduce ymm0 to scalar sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vzeroupper
    vmovapd %xmm0, %xmm1
    vpshufd $0x4e, %xmm1, %xmm2   # high/low swap
    vaddsd %xmm2, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd (%r13,%r10,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%r10,8)

    incq %r10
    cmpq %r15, %r10
    jl .Louter_avx
    jmp .Ldone

.Lscalar:
    # Simple scalar loop for n < 4
    xorl %r10d, %r10d
.Louter_scalar_i:
    # x1[i]
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r11d, %r11d
.Lloop1_s:
    cmpq %r15, %r11
    jge .Lloop1_end
    # compute (i*n + j)*8
    movq %r15, %rdx
    imulq %r10, %rdx
    addq %r11, %rdx
    shlq $3, %rdx
    movq %rbp, %rsi
    addq %rdx, %rsi
    vmovsd (%rsi), %xmm1
    vmovsd (%r14,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    jmp .Lloop1_s
.Lloop1_end:
    vaddsd (%r12,%r10,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%r10,8)

    # x2[i]
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r11d, %r11d
.Lloop2_s:
    cmpq %r15, %r11
    jge .Lloop2_end
    # compute (j*n + i)*8
    movq %r15, %rdx
    imulq %r11, %rdx
    addq %r10, %rdx
    shlq $3, %rdx
    movq %rbp, %rsi
    addq %rdx, %rsi
    vmovsd (%rsi), %xmm1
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
    popq %rbp
    popq %rbx
    ret
