.text
.globl gesummv
gesummv:
    # Save callee-saved registers we plan to use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta, rcx = A, r8 = B, r9 = tmp
    # stack: x (8), y (16)
    # After 6 pushes, stack offsets: return addr at rsp+48, x at rsp+56, y at rsp+64

    movq %rdi, %r15          # r15 = n
    movq 56(%rsp), %r12      # r12 = x pointer
    movq 64(%rsp), %r13      # r13 = y pointer

    # Save alpha and beta in callee-saved XMM registers (use memory instead)
    vmovsd %xmm0, -8(%rsp)   # save alpha on stack
    vmovsd %xmm1, -16(%rsp)  # save beta on stack

    # Outer loop over rows
    xorl %ebx, %ebx          # row index i = 0
.Lrow_loop:
    cmpq %r15, %rbx
    jge .Ldone

    # compute A_row = A + i*n, B_row = B + i*n
    movq %rbx, %rax
    imulq %r15, %rax         # rax = i*n
    leaq (%rcx,%rax,8), %r10 # r10 = A_row
    leaq (%r8,%rax,8), %r11  # r11 = B_row

    # Initialize accumulators for tmp and y (row dot products)
    vxorpd %ymm0, %ymm0, %ymm0   # tmp_acc = 0
    vxorpd %ymm1, %ymm1, %ymm1   # y_acc = 0

    # Inner loop over j (in steps of 4, using AVX2)
    xorl %edx, %edx              # j = 0
.Linner:
    cmpq %r15, %rdx
    jge .Linner_done

    # Check if we can do 4 elements (j+3 < n)
    leaq 3(%rdx), %rax
    cmpq %r15, %rax
    jge .Lscalar

    # 4-wide vector part: load A, B, x
    vmovupd (%r10,%rdx,8), %ymm2   # A[i][j..j+3]
    vmovupd (%r11,%rdx,8), %ymm3   # B[i][j..j+3]
    vmovupd (%r12,%rdx,8), %ymm4   # x[j..j+3]

    vfmadd231pd %ymm2, %ymm4, %ymm0  # tmp_acc += A * x
    vfmadd231pd %ymm3, %ymm4, %ymm1  # y_acc += B * x

    addq $4, %rdx
    jmp .Linner

.Lscalar:
    # Handle remaining elements one at a time
    movq %rdx, %rax
.Lscalar_loop:
    cmpq %r15, %rax
    jge .Linner_done

    vmovsd (%r10,%rax,8), %xmm2
    vmovsd (%r11,%rax,8), %xmm3
    vmovsd (%r12,%rax,8), %xmm4
    vfmadd231sd %xmm2, %xmm4, %xmm0  # add to low of ymm0
    vfmadd231sd %xmm3, %xmm4, %xmm1

    incq %rax
    jmp .Lscalar_loop

.Linner_done:
    # Reduce the 4 accumulators for tmp and y
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0   # tmp result in low of xmm0

    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1   # y result in low of xmm1

    # Store tmp[i]
    vmovsd %xmm0, (%r9,%rbx,8)

    # Load saved alpha and beta
    vmovsd -8(%rsp), %xmm8
    vmovsd -16(%rsp), %xmm9

    # Compute y = alpha * tmp + beta * y
    vmulsd %xmm8, %xmm0, %xmm0
    vmulsd %xmm9, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rbx,8)

    incq %rbx
    jmp .Lrow_loop

.Ldone:
    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
