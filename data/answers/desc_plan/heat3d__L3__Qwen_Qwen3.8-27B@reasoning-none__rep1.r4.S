.text
.globl heat3d
.type  heat3d, @function

.section .rodata
.align 8
.LC0:
    .double 0.125

.text

heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = tsteps
    movq    %rsi, %r13        # r13 = n

    # Strides
    movq    %r13, %r14
    imulq   $8, %r14          # r14 = n*8
    movq    %r13, %r15
    imulq   %r13, %r15
    imulq   $8, %r15          # r15 = n*n*8

    movq    %r13, %rbx
    decq    %rbx              # rbx = n-1

    testq   %r12, %r12
    jle     .Ldone

.Ltstep:
    # A -> B
    movq    %rdx, %rsi
    movq    %rcx, %rdi
    call    .Lhalf

    # B -> A
    movq    %rcx, %rsi
    movq    %rdx, %rdi
    call    .Lhalf

    decq    %r12
    jg      .Ltstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # .Lhalf: rsi=src, rdi=dst, r13=n, r14=stride_j, r15=stride_i, rbx=n-1
.Lhalf:
    movq    $1, %r8
.Lhi:
    cmpq    %rbx, %r8
    jge     .Lhalf_done

    movq    %r8, %r10
    imulq   %r15, %r10        # r10 = i * stride_i

    movq    $1, %r11
.Lhj:
    cmpq    %rbx, %r11
    jge     .Lhj_done

    movq    %r11, %rax
    imulq   %r14, %rax
    addq    %r10, %rax        # rax = offset_ij

    leaq    (%rsi, %rax), %rcx    # rcx = &src[i][j][0]
    leaq    (%rdi, %rax), %rdx    # rdx = &dst[i][j][0]

    movq    $1, %r9
.Lhk:
    cmpq    %rbx, %r9
    jge     .Lhk_done

    leaq    (%rcx, %r9, 8), %rax  # rax = &src[i][j][k]
    leaq    (%rdx, %r9, 8), %rdx  # rdx = &dst[i][j][k]

    vmovsd  (%rax), %xmm0         # center
    vmovsd  -8(%rax), %xmm1       # k-1
    vmovsd  8(%rax), %xmm2        # k+1

    movq    %rax, %r11
    subq    %r15, %r11
    vmovsd  (%r11), %xmm3         # i-1

    movq    %rax, %r11
    addq    %r15, %r11
    vmovsd  (%r11), %xmm4         # i+1

    movq    %rax, %r11
    subq    %r14, %r11
    vmovsd  (%r11), %xmm5         # j-1

    movq    %rax, %r11
    addq    %r14, %r11
    vmovsd  (%r11), %xmm6         # j+1

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm11

    # 6 * center
    vaddsd  %xmm0, %xmm0, %xmm12
    vaddsd  %xmm12, %xmm12, %xmm13
    vaddsd  %xmm0, %xmm13, %xmm14
    vaddsd  %xmm0, %xmm14, %xmm15

    vsubsd  %xmm15, %xmm11, %xmm13    # laplacian

    # new = center + 0.125 * laplacian
    vmovsd  .LC0, %xmm14
    vmulsd  %xmm14, %xmm13, %xmm13
    vaddsd  %xmm0, %xmm13, %xmm0

    vmovsd  %xmm0, (%rdx)

    incq    %r9
    jmp     .Lhk

.Lhk_done:
    incq    %r11
    jmp     .Lhj

.Lhj_done:
    incq    %r8
    jmp     .Lhi

.Lhalf_done:
    ret

.size heat3d, .-heat3d
