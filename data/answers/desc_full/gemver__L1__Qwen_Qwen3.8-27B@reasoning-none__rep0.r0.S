    .file   "gemver.S"
    .globl  gemver
    .type   gemver, @function
    .text
    .align 16
    .p2align 4
gemver:
    # System V ABI:
    # %rdi=n, %xmm0=alpha, %xmm1=beta, %rsi=A, %rdx=u1, %rcx=v1, %r8=u2, %r9=v2
    # [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp

    # Save params
    movq    %rdi, -8(%rbp)
    movsd   %xmm0, -16(%rbp)
    movsd   %xmm1, -24(%rbp)
    movq    %rsi, -32(%rbp)
    movq    %rdx, -40(%rbp)
    movq    %rcx, -48(%rbp)
    movq    %r8, -56(%rbp)
    movq    %r9, -64(%rbp)
    movq    16(%rbp), -72(%rbp)
    movq    24(%rbp), -80(%rbp)
    movq    32(%rbp), -88(%rbp)
    movq    40(%rbp), -96(%rbp)

    # Assign to callee-saved regs
    movq    -8(%rbp), %r12     # n
    movq    -32(%rbp), %r13    # A
    movq    -40(%rbp), %r14    # u1
    movq    -48(%rbp), %r15    # v1
    movq    -56(%rbp), %r11    # u2
    movq    -64(%rbp), %r10    # v2
    movq    -72(%rbp), %r9     # w
    movq    -80(%rbp), %r8     # x
    movq    -88(%rbp), %r10    # y  -- conflict with v2!
    movq    -96(%rbp), %r9     # z  -- conflict with w!

    # I keep hitting conflicts. Let me just use %r12=n, %r13=A, and load everything else from stack when needed.
    # Or better: use all callee-saved regs and a couple of locals.

    # Final register plan:
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # r11 = u2
    # r10 = v2
    # r9  = w
    # r8  = x
    # y and z: load from stack (-88 and -96) as needed

    # Let me reload y and z pointers:
    movq    -88(%rbp), %r15    # No, r15 is v1.
    
    # I'll just use %rax, %rbx, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15
    # and load y, z pointers into r8 and r9 at the start of each step that needs them.

    # OK, final clean version:
    movq    -8(%rbp), %r12     # n
    movq    -32(%rbp), %r13    # A
    movq    -40(%rbp), %r14    # u1
    movq    -48(%rbp), %r15    # v1
    movq    -56(%rbp), %r11    # u2
    movq    -64(%rbp), %r10    # v2

    # Step 1: update A
    movq    $0, %rax
.Lstep1_i:
    cmpq    %r12, %rax
    jge     .Lstep2_start

    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r13, %rcx), %rcx  # &A[i*n]

    movsd   (%r14, %rax, 8), %xmm0  # u1[i]
    movsd   (%r11, %rax, 8), %xmm1  # u2[i]

    movq    $0, %rdx
.Lstep1_j:
    cmpq    %r12, %rdx
    jge     .Lstep1_i_next

    movsd   (%r15, %rdx, 8), %xmm2  # v1[j]
    movsd   (%r10, %rdx, 8), %xmm3  # v2[j]
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0

    movsd   (%rcx, %rdx, 8), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rcx, %rdx, 8)

    incq    %rdx
    jmp     .Lstep1_j

.Lstep1_i_next:
    incq    %rax
    jmp     .Lstep1_i

.Lstep2_start:
    # Step 2: x[i] += beta * dot(A[:,i], y)
    movq    -80(%rbp), %r8     # x
    movq    -88(%rbp), %r9     # y
    movsd   -24(%rbp), %xmm5   # beta

    movq    $0, %rax
.Lstep2_i:
    cmpq    %r12, %rax
    jge     .Lstep3_start

    # dot product
    xorpd   %xmm0, %xmm0       # acc
    movq    $0, %rdx
.Lstep2_j:
    cmpq    %r12, %rdx
    jge     .Lstep2_i_next

    movq    %rdx, %rcx
    imulq   %r12, %rcx
    leaq    (%r13, %rcx), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm1       # A[j][i]
    movsd   (%r9, %rdx, 8), %xmm2  # y[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lstep2_j

.Lstep2_i_next:
    # x[i] += beta * acc
    mulsd   %xmm5, %xmm0
    movsd   (%r8, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8, %rax, 8)

    incq    %rax
    jmp     .Lstep2_i

.Lstep3_start:
    # Step 3: x[i] += z[i]
    movq    -96(%rbp), %r9     # z
    movq    $0, %rax
.Lstep3_i:
    cmpq    %r12, %rax
    jge     .Lstep4_start

    movsd   (%r8, %rax, 8), %xmm0
    movsd   (%r9, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8, %rax, 8)

    incq    %rax
    jmp     .Lstep3_i

.Lstep4_start:
    # Step 4: w[i] += alpha * dot(A[i,:], x)
    movq    -72(%rbp), %r9     # w
    movsd   -16(%rbp), %xmm5   # alpha
    movq    $0, %rax
.Lstep4_i:
    cmpq    %r12, %rax
    jge     .Ldone

    # dot product: sum_j A[i][j] * x[j]
    xorpd   %xmm0, %xmm0
    movq    $0, %rdx
    leaq    (%r13, %rax, 8), %rcx
    scale   # no, imul
    # Actually A[i*n + j], so base = A + i*n
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r13, %rcx), %rcx

.Lstep4_j:
    cmpq    %r12, %rdx
    jge     .Lstep4_i_next

    movsd   (%rcx, %rdx, 8), %xmm1  # A[i][j]
    movsd   (%r8, %rdx, 8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lstep4_j

.Lstep4_i_next:
    # w[i] += alpha * acc
    mulsd   %xmm5, %xmm0
    movsd   (%r9, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9, %rax, 8)

    incq    %rax
    jmp     .Lstep4_i

.Ldone:
    addq    $64, %rsp
    popq    %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
