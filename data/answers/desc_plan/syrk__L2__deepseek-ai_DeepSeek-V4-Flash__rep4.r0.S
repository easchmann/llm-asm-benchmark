.globl syrk
.section .text

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Preserve alpha in xmm8 and beta in xmm9 (callee-saved in AVX context, but we use non-volatile XMM registers)
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # rdi = n, rsi = m, rdx = C, rcx = A
    # Save n and m
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = m

    # Outer loop over i from 0 to n-1
    xorq %r14, %r14          # r14 = i = 0
.Li_loop:
    cmpq %r12, %r14
    jge .Ldone

    # Compute A_i pointer: A + i*m*8
    movq %r13, %rax
    imulq %r14, %rax         # i * m
    shlq $3, %rax            # *8
    addq %rcx, %rax          # + A
    movq %rax, %rbp          # rbp = A_i

    # Compute C_i pointer: C + i*n*8
    movq %r12, %rax
    imulq %r14, %rax         # i * n
    shlq $3, %rax            # *8
    addq %rdx, %rax          # + C
    movq %rax, %r15          # r15 = C_i

    # Inner loop over j from 0 to i
    xorq %rbx, %rbx          # rbx = j = 0
.Lj_loop:
    cmpq %r14, %rbx
    jg .Lnext_i

    # Compute A_j pointer: A + j*m*8
    movq %r13, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %rcx, %rax          # rax = A_j

    # Vector loop over k, process 4 doubles at a time
    xorq %r10, %r10          # r10 = k = 0
    # accumulator ymm0 = 0.0
    vxorpd %ymm0, %ymm0, %ymm0

    # Check if m >= 4
    movq %r13, %r11
    andq $-4, %r11           # r11 = floor(m/4)*4
    testq %r11, %r11
    jz .Lscalar_tail

.Lk_vec:
    cmpq %r11, %r10
    jge .Lscalar_tail

    # Load 4 doubles from A_i + k*8
    vmovupd (%rbp,%r10,8), %ymm1
    # Load 4 doubles from A_j + k*8
    vmovupd (%rax,%r10,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r10
    jmp .Lk_vec

.Lscalar_tail:
    # Handle remaining k < m
    cmpq %r13, %r10
    jge .Ldot_done

.Lk_scalar:
    cmpq %r13, %r10
    jge .Ldot_done
    # Load scalar A_i[k], A_j[k]
    movsd (%rbp,%r10,8), %xmm1
    movsd (%rax,%r10,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r10
    jmp .Lk_scalar

.Ldot_done:
    # Horizontal add of ymm0 to get dot product
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0   # xmm0 = dot

    # Compute C_i[j] = alpha * dot + beta * C_i[j]
    movsd (%r15,%rbx,8), %xmm1   # load C_i[j]
    mulsd %xmm9, %xmm1           # beta * C
    mulsd %xmm8, %xmm0           # alpha * dot
    addsd %xmm1, %xmm0           # + beta*C
    movsd %xmm0, (%r15,%rbx,8)   # store back

    # Next j
    incq %rbx
    jmp .Lj_loop

.Lnext_i:
    # Next i
    incq %r14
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
