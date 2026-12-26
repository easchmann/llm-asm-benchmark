.text
.globl syrk
syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move scalars to safe registers
    vmovsd %xmm0, %xmm6      # alpha
    vmovsd %xmm1, %xmm7      # beta

    # rdi = n, rsi = m, rdx = C, rcx = A
    # r8  = i (outer loop)
    # r9  = j (inner loop)
    # r10 = k (dot product loop)
    # r11 = temporary pointer
    # r12 = saved i
    # r13 = saved j
    # r14 = pointer to C(i,j) / base C row
    # r15 = pointer to A row i

    xorl %r8d, %r8d          # i = 0
    
.Louter:
    cmpq %rdi, %r8           # if i >= n, done
    jge .Ldone

    # compute baseC = C + i*n
    movq %rdx, %r14
    movq %r8, %rax
    imulq %rdi, %rax         # i*n
    leaq (%rdx,%rax,8), %r14 # r14 = C + i*n*8

    # compute baseA_i = A + i*m
    movq %rcx, %r15
    movq %r8, %rax
    imulq %rsi, %rax         # i*m
    leaq (%rcx,%rax,8), %r15 # r15 = A + i*m*8

    # inner loop j = 0 .. i
    xorl %r9d, %r9d          # j = 0

.Linner:
    cmpq %r8, %r9            # if j > i, break
    jg .Lnext_i

    # compute baseA_j = A + j*m
    movq %rcx, %r11
    movq %r9, %rax
    imulq %rsi, %rax         # j*m
    leaq (%rcx,%rax,8), %r11 # r11 = A + j*m*8

    # dot-product loop over k = 0 .. m-1
    xorl %r10d, %r10d        # k = 0
    vxorpd %ymm2, %ymm2, %ymm2   # acc = 0

    # vectorized part: 4 doubles at a time
    movq %rsi, %rax
    andq $-4, %rax           # multiple of 4
    je .Lscalar_remainder    # if m < 4, skip vector loop

.Lvector:
    cmpq %r10, %rax
    je .Lvector_done
    vmovupd (%r15,%r10,8), %ymm3      # A[i][k:k+3]
    vmovupd (%r11,%r10,8), %ymm4      # A[j][k:k+3]
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %r10
    jmp .Lvector

.Lvector_done:
    # horizontal sum of ymm2 -> xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2   # xmm2[0] = total sum

    # scalar remainder
.Lscalar_remainder:
    cmpq %rsi, %r10
    jge .Ldot_done

.Lscalar:
    vmovsd (%r15,%r10,8), %xmm3
    vmovsd (%r11,%r10,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %r10
    cmpq %rsi, %r10
    jl .Lscalar

.Ldot_done:
    # compute C[i][j] = alpha*sum + beta*C[i][j]
    vmulsd %xmm6, %xmm2, %xmm2      # alpha * sum
    movq %r14, %rax
    leaq (%rax,%r9,8), %r13         # r13 = &C[i][j]
    vmovsd (%r13), %xmm3
    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    vmovsd %xmm2, (%r13)

    # next j
    incq %r9
    jmp .Linner

.Lnext_i:
    incq %r8
    jmp .Louter

.Ldone:
    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
