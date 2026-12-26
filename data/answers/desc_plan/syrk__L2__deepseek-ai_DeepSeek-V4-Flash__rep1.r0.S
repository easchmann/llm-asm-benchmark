.section .text
.globl syrk
syrk:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    # rdx = C, rcx = A

    mov %rdi, %r14        # r14 = n
    mov %rsi, %r15        # r15 = m
    mov %rdx, %r13        # r13 = C base
    mov %rcx, %r12        # r12 = A base

    # xmm0 = alpha, xmm1 = beta (preserved throughout)

    # Outer loop over i = 0 .. n-1
    xor %rbp, %rbp        # i = 0
.Louter_loop:
    cmp %r14, %rbp
    jge .Ldone

    # Compute A_i_base = A + i*m*8
    mov %rbp, %rax
    imul %r15, %rax
    shl $3, %rax          # *8
    lea (%r12,%rax), %r8  # r8 = &A[i][0]

    # Inner loop over j = 0 .. i
    xor %rbx, %rbx        # j = 0
.Linner_loop:
    cmp %rbp, %rbx
    jg .Lnext_i           # j > i ? exit inner

    # Compute A_j_base = A + j*m*8
    mov %rbx, %rax
    imul %r15, %rax
    shl $3, %rax
    lea (%r12,%rax), %r9  # r9 = &A[j][0]

    # Compute C_ij address = C + (i*n + j)*8
    mov %rbp, %rax
    imul %r14, %rax
    add %rbx, %rax
    shl $3, %rax
    lea (%r13,%rax), %r10 # r10 = &C[i][j]

    # --- Dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # Use vector accumulator ymm2 = 0
    vxorpd %ymm2, %ymm2, %ymm2

    # k = 0
    xor %rax, %rax        # k = 0

    # main vector loop if m >= 4
    mov %r15, %r11
    and $-4, %r11         # r11 = m - (m % 4), multiple of 4
.Lvector_loop:
    cmp %r11, %rax
    jge .Lremainder

    # Load A[i][k..k+3]
    vmovupd (%r8,%rax,8), %ymm3
    # Load A[j][k..k+3]
    vmovupd (%r9,%rax,8), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm2

    add $4, %rax
    jmp .Lvector_loop

.Lremainder:
    # Scalar accumulator in xmm8 = 0
    vxorpd %xmm8, %xmm8, %xmm8

.Lremainder_loop:
    cmp %r15, %rax
    jge .Ldone_dot

    vmovsd (%r8,%rax,8), %xmm5
    vmovsd (%r9,%rax,8), %xmm6
    vmulsd %xmm5, %xmm6, %xmm7
    vaddsd %xmm7, %xmm8, %xmm8
    inc %rax
    jmp .Lremainder_loop

.Ldone_dot:
    # Reduce vector accumulator (ymm2) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # now xmm2[0] = sum

    # Add scalar remainder to vector scalar
    vaddsd %xmm8, %xmm2, %xmm2    # total dot product

    # Compute: C_ij = alpha * dot + beta * C_ij
    vmovsd (%r10), %xmm7          # load old C
    vmulsd %xmm0, %xmm2, %xmm2    # alpha * dot
    vmulsd %xmm1, %xmm7, %xmm7    # beta * oldC
    vaddsd %xmm7, %xmm2, %xmm2    # result
    vmovsd %xmm2, (%r10)          # store back

    # next j
    inc %rbx
    jmp .Linner_loop

.Lnext_i:
    inc %rbp
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
