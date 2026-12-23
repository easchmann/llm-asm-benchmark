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
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = B

    # Precompute strides
    movq    %r13, %rbx
    imulq   $8, %rbx          # rbx = n*8 (stride_j in bytes)
    movq    %r13, %r11
    imulq   %r13, %r11
    imulq   $8, %r11          # r11 = n*n*8 (stride_i in bytes)

    testq   %r12, %r12
    jle     .Ldone

.Ltstep:
    # Forward: A -> B
    movq    %r14, %rdx        # src = A
    movq    %r15, %rcx        # dst = B
    call    .Lhalf

    # Backward: B -> A
    movq    %r15, %rdx        # src = B
    movq    %r14, %rcx        # dst = A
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

# .Lhalf: rdx=src, rcx=dst, r13=n, rbx=stride_j, r11=stride_i
.Lhalf:
    movq    $1, %r8           # i = 1
.Lhi:
    # Check i < n-1 (i.e., i <= n-2)
    leaq    -2(%r13), %rax
    cmpq    %rax, %r8
    jle     .Lhalf_done

    # rax = i * stride_i
    movq    %r8, %rax
    imulq   %r11, %rax

    movq    $1, %r9           # j = 1
.Lhj:
    leaq    -2(%r13), %rax2
    cmpq    %rax2, %r9
    jle     .Lhj_done

    # rax2 = j * stride_j
    movq    %r9, %rax2
    imulq   %rbx, %rax2

    # rax3 = i*stride_i + j*stride_j
    addq    %rax, %rax2       # rax2 = offset for [i][j][0]

    # src_ptr_base = src + offset
    leaq    (%rdx, %rax2), %rax3
    # dst_ptr_base = dst + offset
    leaq    (%rcx, %rax2), %rdx3

    movq    $1, %r10          # k = 1
.Lhk:
    leaq    -2(%r13), %rax4
    cmpq    %rax4, %r10
    jle     .Lhk_done

    # rax5 = &src[i][j][k] = src_ptr_base + k*8
    leaq    (%rax3, %r10, 8), %rax5
    # rdx4 = &dst[i][j][k] = dst_ptr_base + k*8
    leaq    (%rdx3, %r10, 8), %rdx4

    # Load center and k-neighbors
    vmovsd  (%rax5), %xmm0        # center
    vmovsd  -8(%rax5), %xmm1      # k-1
    vmovsd  8(%rax5), %xmm2       # k+1

    # i-neighbors: src[i-1][j][k] and src[i+1][j][k]
    # i-1: rax5 - stride_i
    leaq    -%r11(%rax5), %rax6
    vmovsd  (%rax6), %xmm3

    # i+1: rax5 + stride_i
    leaq    %r11(%rax5), %rax6
    vmovsd  (%rax6), %xmm4

    # j-neighbors: src[i][j-1][k] and src[i][j+1][k]
    # j-1: rax5 - stride_j
    leaq    -%rbx(%rax5), %rax6
    vmovsd  (%rax6), %xmm5

    # j+1: rax5 + stride_j
    leaq    %rbx(%rax5), %rax6
    vmovsd  (%rax6), %xmm6

    # Compute second differences
    # diff_k = (k-1) + (k+1) - 2*center
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm0, %xmm0, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7    # diff_k

    # diff_i = (i-1) + (i+1) - 2*center
    vaddsd  %xmm3, %xmm4, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7    # WRONG, need separate

    # Let me redo:
    # diff_k = xmm1 + xmm2 - 2*xmm0
    # diff_i = xmm3 + xmm4 - 2*xmm0
    # diff_j = xmm5 + xmm6 - 2*xmm0

    # 2*center
    vaddsd  %xmm0, %xmm0, %xmm8    # xmm8 = 2*center

    # diff_k
    vaddsd  %xmm1, %xmm2, %xmm9
    vsubsd  %xmm8, %xmm9, %xmm9    # xmm9 = diff_k

    # diff_i
    vaddsd  %xmm3, %xmm4, %xmm10
    vsubsd  %xmm8, %xmm10, %xmm10  # xmm10 = diff_i

    # diff_j
    vaddsd  %xmm5, %xmm6, %xmm11
    vsubsd  %xmm8, %xmm11, %xmm11  # xmm11 = diff_j

    # total = diff_k + diff_i + diff_j
    vaddsd  %xmm9, %xmm10, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm12

    # new = center + 0.125 * total
    vmovsd  .LC0, %xmm13
    vmulsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm0, %xmm12, %xmm12

    vmovsd  %xmm12, (%rdx4)

    incq    %r10
    jmp     .Lhk

.Lhk_done:
    incq    %r9
    jmp     .Lhj

.Lhj_done:
    incq    %r8
    jmp     .Lhi

.Lhalf_done:
    ret

.size heat3d, .-heat3d
