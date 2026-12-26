.text
.globl heat3d

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    testq   %r12, %r12
    jle     .done

    movq    %r13, %r10
    imulq   %r13, %r10
    imulq   $8, %r10            # r10 = i_stride = n*n*8
    movq    %r13, %r11
    imulq   $8, %r11            # r11 = j_stride = n*8
    movq    %r13, %rbx
    subq    $2, %rbx            # rbx = n-2

    movsd   .LC0(%rip), %xmm8   # 0.125
    movsd   .LC1(%rip), %xmm9   # 0.25

.tloop:
    movq    %r14, %rdi
    movq    %r15, %rsi
    call    .dopass
    movq    %r15, %rdi
    movq    %r14, %rsi
    call    .dopass
    decq    %r12
    jne     .tloop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.125
.LC1:
    .double 0.25

    .text

# .dopass(rdi = src, rsi = dst, r10 = i_stride, r11 = j_stride, rbx = n-2,
#         xmm8 = 0.125, xmm9 = 0.25)
.dopass:
    movq    $1, %r8             # i
.L_i:
    cmpq    %rbx, %r8
    jg      .L_i_done

    movq    %r8, %rax
    imulq   %r10, %rax
    addq    %r11, %rax          # + j=1 stride
    addq    $8, %rax            # + k=1 offset

    movq    $1, %r9             # j
    movq    %rax, %r12          # r12 = base offset of (i, j, 1) for current j

.L_j:
    cmpq    %rbx, %r9
    jg      .L_j_done

    leaq    (%rdi,%r12), %r13   # src ptr at (i,j,1)
    leaq    (%rsi,%r12), %r14   # dst ptr at (i,j,1)

    movq    $1, %rdx            # k

.L_k:
    cmpq    %rbx, %rdx
    jg      .L_k_done

    # r13 = &src[i,j,k]   starting at k=1, advancing by 8
    # r14 = &dst[i,j,k]

    # Load center and neighbors
    movsd   (%r13,%r10), %xmm0  # i+1
    addsd   (%r13,%r11), %xmm0  # j+1
    addsd   8(%r13), %xmm0      # k+1

    movq    %r10, %rcx
    negq    %rcx
    addsd   (%r13,%rcx), %xmm0  # i-1
    movq    %r11, %rcx
    negq    %rcx
    addsd   (%r13,%rcx), %xmm0  # j-1
    addsd   -8(%r13), %xmm0     # k-1

    mulsd   %xmm8, %xmm0        # * 0.125

    movsd   (%r13), %xmm1       # center
    mulsd   %xmm9, %xmm1        # * 0.25
    addsd   %xmm1, %xmm0

    movsd   %xmm0, (%r14)

    addq    $8, %r13
    addq    $8, %r14
    incq    %rdx
    jmp     .L_k

.L_k_done:
    addq    %r11, %r12          # advance to next j
    incq    %r9
    jmp     .L_j

.L_j_done:
    incq    %r8
    jmp     .L_i

.L_i_done:
    ret
