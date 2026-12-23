    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # %rbp is used as a scratch register (still saved/restored)

    movq    %rdi, %r8           # r8  = tsteps
    movq    %rsi, %r10          # r10 = n
    movq    %rdx, %r11          # r11 = A
    movq    %rcx, %r15          # r15 = B

    movq    %r10, %r12
    shlq    $3, %r12            # r12 = n*8      (byte stride for j)
    movq    %r10, %r13
    imulq   %r10, %r13
    shlq    $3, %r13            # r13 = n^2*8    (byte stride for i)

    leaq    -2(%r10), %rbx      # rbx = n-2  (last valid index)

.Ltime:
    testq   %r8, %r8
    jle     .Ldone

    movq    %r11, %r14          # r14 = src  (first pass: A)
    movq    %r15, %r9           # r9  = dst  (first pass: B)

.Lpass:
    movq    $1, %rax            # i = 1
.Li:
    cmpq    %rbx, %rax
    jg      .Lpass_done

    movq    $1, %rcx            # j = 1
.Lj:
    cmpq    %rbx, %rcx
    jg      .Li_next

    movq    %rax, %rsi
    imulq   %r13, %rsi          # i * n^2*8
    movq    %rcx, %rbp
    imulq   %r12, %rbp          # j * n*8
    addq    %rbp, %rsi          # rsi = row base byte offset

    movq    $1, %rdx            # k = 1
.Lk:
    cmpq    %rbx, %rdx
    jg      .Lj_next

    leaq    (%rsi,%rdx,8), %rdi
    addq    %r14, %rdi          # rdi = &src(i,j,k)

    vmovsd  (%rdi), %xmm0       # C = src(i,j,k)

    # k-direction
    vmovsd  8(%rdi), %xmm1      # (i,j,k+1)
    vmovsd  -8(%rdi), %xmm2     # (i,j,k-1)
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1

    # j-direction (stride = r12)
    vmovsd  (%rdi,%r12), %xmm2  # (i,j+1,k)
    movq    %rdi, %rbp
    subq    %r12, %rbp
    vmovsd  (%rbp), %xmm3       # (i,j-1,k)
    vaddsd  %xmm3, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2

    # i-direction (stride = r13)
    vmovsd  (%rdi,%r13), %xmm4  # (i+1,j,k)
    movq    %rdi, %rbp
    subq    %r13, %rbp
    vmovsd  (%rbp), %xmm5       # (i-1,j,k)
    vaddsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1

    vmulsd  .LC0(%rip), %xmm1, %xmm1    # * 0.125
    vaddsd  (%rdi), %xmm1, %xmm1        # + C

    movq    %rdi, %rbp
    subq    %r14, %rbp
    addq    %r9, %rbp
    vmovsd  %xmm1, (%rbp)               # store to dst

    addq    $1, %rdx
    jmp     .Lk

.Lj_next:
    addq    $1, %rcx
    jmp     .Lj

.Li_next:
    addq    $1, %rax
    jmp     .Li

.Lpass_done:
    cmpq    %r11, %r14          # was this pass A->B?
    jne     .Lstep_done
    movq    %r15, %r14          # second pass: src = B
    movq    %r11, %r9           #              dst = A
    jmp     .Lpass

.Lstep_done:
    decq    %r8
    jmp     .Ltime

.Ldone:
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
    .quad   0x3fc0000000000000   # 0.125
