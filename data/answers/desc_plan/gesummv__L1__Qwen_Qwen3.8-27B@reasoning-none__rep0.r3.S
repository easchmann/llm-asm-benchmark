    .globl gesummv
    .text

gesummv:
    # System V ABI:
    # %rdi = n
    # %xmm0 = alpha (scalar double)
    # %xmm1 = beta (scalar double)
    # %rcx = A
    # %r8  = B
    # %r9  = tmp
    # %rsp+8 = x
    # %rsp+16 = y

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # Adjust stack pointer to account for pushed registers
    # rsp + 8: x
    # rsp + 16: y
    # rsp + 24: rbx
    # rsp + 32: r12
    # rsp + 40: r13
    # rsp + 48: r14
    # rsp + 56: r15
    # rsp + 64: r10
    # rsp + 72: r11
    # Original rsp is now at rsp + 80

    movq 16(%rsp), %r13      # x (originally at rsp+8, now at rsp+16 after 1 push? No, we pushed 7 registers)
    # Let's re-calculate the stack layout carefully.
    # Before any push:
    # rsp+0: return address
    # rsp+8: x
    # rsp+16: y
    # After pushing rbx:
    # rsp+0: rbx
    # rsp+8: return address
    # rsp+16: x
    # rsp+24: y
    # After pushing r12, r13, r14, r15, r10, r11 (6 more pushes):
    # Total pushes: 7
    # New rsp = old_rsp - 56
    # So old_rsp = new_rsp + 56
    # x is at old_rsp + 8 = new_rsp + 64
    # y is at old_rsp + 16 = new_rsp + 72

    movq 64(%rsp), %r13      # x
    movq 72(%rsp), %r14      # y
    movq %rcx, %r10          # A
    movq %r8, %r11           # B
    movq %r9, %r12           # tmp
    movapd %xmm0, %xmm5      # alpha
    movapd %xmm1, %xmm6      # beta
    movq %rdi, %rbx          # n

    testq %rbx, %rbx
    jle .Ldone

    xorq %r15, %r15          # row index i

.Louter:
    # Compute row offsets
    # offset = i * n * 8
    movq %rbx, %rax
    imulq %r15, %rax         # rax = i * n
    shlq $3, %rax            # rax = i * n * 8

    leaq (%r10,%rax), %rcx   # A row start
    leaq (%r11,%rax), %rdx   # B row start

    # tmp + i*8 and y + i*8
    leaq (%r12,%rax), %r8
    leaq (%r14,%rax), %r9

    # Initialize accumulators to zero
    vpxor %ymm3, %ymm3, %ymm3
    vpxor %ymm4, %ymm4, %ymm4

    # Prepare inner loop
    movq %rbx, %r15          # remaining columns
    movq %r13, %rsi          # x pointer

    # Vector loop: 4 doubles at a time
.Lvec_loop:
    cmpq $4, %r15
    jl .Lvec_end

    vmovupd (%rcx), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2

    # tmp_acc += A_row * x_vec
    vmulpd %ymm0, %ymm2, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3

    # y_acc += B_row * x_vec
    vmulpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4

    addq $32, %rcx
    addq $32, %rdx
    addq $32, %rsi
    subq $4, %r15
    jmp .Lvec_loop

.Lvec_end:
    # Scalar remainder loop
.Lscalar_loop:
    testq %r15, %r15
    jle .Lrow_done

    vmovsd (%rcx), %xmm0
    vmovsd (%rdx), %xmm1
    vmovsd (%rsi), %xmm2

    vmulsd %xmm0, %xmm2, %xmm7
    vaddsd %xmm7, %xmm3, %xmm3

    vmulsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4

    addq $8, %rcx
    addq $8, %rdx
    addq $8, %rsi
    decq %r15
    jmp .Lscalar_loop

.Lrow_done:
    # Reduce ymm3 (4 doubles) to scalar sum in xmm3
    # ymm3 = [d0, d1, d2, d3]
    # Lower 128: [d0, d1], Upper 128: [d2, d3]
    vextractf128 $1, %ymm3, %xmm7   # xmm7 = [d2, d3]
    vaddpd %xmm7, %xmm3, %xmm3      # xmm3 = [d0+d2, d1+d3]
    haddpd %xmm3, %xmm3             # xmm3 = [d0+d1+d2+d3, d0+d1+d2+d3]
    # The result is in the lower 64 bits of xmm3

    # Reduce ymm4 (4 doubles) to scalar sum in xmm4
    vextractf128 $1, %ymm4, %xmm7   # xmm7 = [e2, e3]
    vaddpd %xmm7, %xmm4, %xmm4      # xmm4 = [e0+e2, e1+e3]
    haddpd %xmm4, %xmm4             # xmm4 = [e0+e1+e2+e3, e0+e1+e2+e3]

    # Store tmp[i] = tmp_acc
    vmovsd %xmm3, (%r8)

    # Compute y[i] = alpha * tmp_acc + beta * y_acc
    # tmp_acc is in lower 64 bits of xmm3
    # y_acc is in lower 64 bits of xmm4
    vmulsd %xmm5, %xmm3, %xmm7      # xmm7 = alpha * tmp_acc
    vmulsd %xmm6, %xmm4, %xmm4      # xmm4 = beta * y_acc
    vaddsd %xmm7, %xmm4, %xmm4      # xmm4 = alpha * tmp_acc + beta * y_acc

    vmovsd %xmm4, (%r9)

    # Next row
    incq %r15
    cmpq %rbx, %r15
    jl .Louter

.Ldone:
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret
