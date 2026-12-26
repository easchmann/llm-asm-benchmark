.text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # A
    movq    %rdx, %r14        # B
    movq    %r8,  %r15        # x
    movq    %rcx, %rdi        # tmp
    # r9 = y
    # xmm0 = alpha, xmm1 = beta
    movapd  %xmm0, %xmm2      # alpha
    movapd  %xmm1, %xmm3      # beta

    # stride = n * 8 (bytes)
    movq    %r12, %rax
    shlq    $3, %rax          # rax = n*8

    movq    %r13, %r10        # row_A = A
    movq    %r14, %r11        # row_B = B

    xorq    %rbx, %rbx        # i = 0

.outer_loop:
    cmpq    %r12, %rbx
    jge     .outer_done

    vxorpd  %ymm4, %ymm4, %ymm4   # tmp_acc = 0
    vxorpd  %ymm5, %ymm5, %ymm5   # y_acc   = 0

    xorq    %rcx, %rcx        # j = 0

.inner_loop:
    cmpq    %r12, %rcx
    jge     .inner_done

    vmovupd (%r15,%rcx,8), %ymm0          # load 4 x elements
    vmovupd (%r10,%rcx,8), %ymm1          # load 4 A elements
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4           # tmp_acc += A*x

    vmovupd (%r11,%rcx,8), %ymm1          # load 4 B elements
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5           # y_acc   += B*x

    addq    $4, %rcx
    jmp     .inner_loop

.inner_done:
    # Horizontal sum of tmp_acc (ymm4) -> xmm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

    # Horizontal sum of y_acc (ymm5) -> xmm5
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    # Remainder loop
    movq    %rcx, %rdx        # j = rcx
.rem_loop:
    cmpq    %r12, %rdx
    jge     .rem_done

    vmovsd  (%r10,%rdx,8), %xmm0      # A[i*n+j]
    vmovsd  (%r15,%rdx,8), %xmm1      # x[j]
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4       # tmp_i += A*x

    vmovsd  (%r11,%rdx,8), %xmm0      # B[i*n+j]
    vmulsd  %xmm1, %xmm0, %xmm0       # reuse x[j]
    vaddsd  %xmm0, %xmm5, %xmm5       # y_i   += B*x

    incq    %rdx
    jmp     .rem_loop

.rem_done:
    # Store tmp[i]
    vmovsd  %xmm4, (%rdi,%rbx,8)

    # y[i] = alpha * tmp_i + beta * y_i
    vmulsd  %xmm2, %xmm4, %xmm4       # alpha * tmp_i
    vmulsd  %xmm3, %xmm5, %xmm5       # beta * y_i
    vaddsd  %xmm4, %xmm5, %xmm5       # y_i

    # Store y[i]
    vmovsd  %xmm5, (%r9,%rbx,8)

    # Next row
    addq    %rax, %r10
    addq    %rax, %r11
    incq    %rbx
    jmp     .outer_loop

.outer_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
