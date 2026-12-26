.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After prologue:
    # rbp = orig_rsp
    # rbx at rsp+8
    # r12 at rsp+16
    # r13 at rsp+24
    # r14 at rsp+32
    # r15 at rsp+40
    # rbp at rsp+48 (saved by push rbp)
    # 
    # Original stack frame (before any pushes):
    #   orig_rsp + 0: return address
    #   orig_rsp + 8: x  (7th arg)
    #   orig_rsp + 16: y  (8th arg)
    #
    # Current rsp = orig_rsp - 56 (rbp + 5 saved regs)
    # So: x is at rsp + 56 + 8 = rsp + 64
    #     y is at rsp + 56 + 16 = rsp + 72

    movq    %rdi, %r12           # r12 = n
    movsd   %rsi, %xmm13         # alpha
    movsd   %rdx, %xmm14         # beta
    movq    %rcx, %r13           # A
    movq    %r8,  %r14           # B
    movq    %r9,  %r15           # tmp
    movq    64(%rsp), %r10       # x
    movq    72(%rsp), %r11       # y

    imulq   $8, %r12, %rbx       # rbx = n * 8 (row stride in bytes)

    xorl    %eax, %eax           # i = 0

.L_outer:
    # Compute row pointers for i
    imulq   %rbx, %rax, %rcx     # rcx = i * row_stride
    leaq    (%r13, %rcx), %r8    # r8 = A_row
    leaq    (%r14, %rcx), %rcx   # rcx = B_row
    movq    %r10, %r9            # r9 = x (current, will advance)

    xorpd   %xmm0, %xmm0         # acc_tmp = 0
    xorpd   %xmm1, %xmm1         # acc_y = 0

    # Vector loop: process 4 at a time
    movq    %r12, %rax
    andq    $-4, %rax, %rax      # rax = vec_count (multiple of 4)
    shrq    $2, %rax             # rax = vec_iters
    jz      .L_skip_vec

.L_vec_loop:
    vmovupd (%r8), %ymm2
    vmovupd (%rcx), %ymm3
    vmovupd (%r9), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm5
    vmulpd  %ymm3, %ymm4, %ymm6

    # Reduce ymm5 to scalar sum
    vextractf128 $1, %ymm5, %xmm7
    vextractf128 $0, %ymm5, %xmm8
    vaddpd    %xmm8, %xmm7, %xmm9
    vshufpd   $1, %xmm9, %xmm9, %xmm9
    vaddsd    %xmm9, %xmm9, %xmm9
    vaddsd    %xmm9, %xmm0, %xmm0

    # Reduce ymm6 to scalar sum
    vextractf128 $1, %ymm6, %xmm7
    vextractf128 $0, %ymm6, %xmm8
    vaddpd    %xmm8, %xmm7, %xmm9
    vshufpd   $1, %xmm9, %xmm9, %xmm9
    vaddsd    %xmm9, %xmm9, %xmm9
    vaddsd    %xmm9, %xmm1, %xmm1

    addq    $32, %r8
    addq    $32, %rcx
    addq    $32, %r9
    decq    %rax
    jnz     .L_vec_loop

.L_skip_vec:
    # Tail loop
    movq    %r12, %rax
    andq    $3, %rax
    jz      .L_skip_tail

.L_tail_loop:
    movsd   (%r8), %xmm2
    movsd   (%rcx), %xmm3
    movsd   (%r9), %xmm4
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    addq    $8, %r8
    addq    $8, %rcx
    addq    $8, %r9
    decq    %rax
    jnz     .L_tail_loop

.L_skip_tail:
    vzeroupper

    # y[i] = alpha * acc_tmp + beta * acc_y
    imulq   $8, %rax, %rcx
    leaq    (%r11, %rcx), %rcx   # &y[i]

    movsd   %xmm0, %xmm2
    mulsd   %xmm13, %xmm2        # alpha * tmp
    movsd   %xmm1, %xmm3
    mulsd   %xmm14, %xmm3        # beta * y
    addsd   %xmm3, %xmm2         # alpha*tmp + beta*y
    movsd   %xmm2, (%rcx)

    incq    %rax
    cmpq    %r12, %rax
    jl      .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
