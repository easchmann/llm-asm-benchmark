    .text
    .globl trmv
trmv:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = n
    movq    %rdi, %r12

    # i = 0
    xorl    %ebx, %ebx

.Louter:
    # if i >= n, done
    cmpq    %r12, %rbx
    jge     .Ldone

    # sum = 0.0 in xmm4 (scalar accumulator)
    xorpd   %xmm4, %xmm4

    # vector accumulator in ymm1 = 0
    vxorpd  %ymm1, %ymm1, %ymm1

    # r11 = i * n
    movq    %rbx, %r11
    imulq   %r12, %r11

    # r13 = L + i*n  (pointer to row i)
    leaq    (%rsi, %r11, 8), %r13

    # j = 0 in r14
    xorl    %r14d, %r14d

    # r15 = i - 3 (vector loop limit)
    movq    %rbx, %r15
    subq    $3, %r15

    # if j > i-3, skip vector loop
    cmpq    %r15, %r14
    jg      .Lvector_done

.Lvector_loop:
    # Load 4 doubles from L_row[j..j+3] and x[j..j+3]
    vmovupd (%r13, %r14, 8), %ymm0
    vmovupd (%rdx, %r14, 8), %ymm2

    # ymm1 += ymm0 * ymm2
    vfmadd231pd %ymm2, %ymm0, %ymm1

    # j += 4
    addq    $4, %r14

    # while j <= i-3
    cmpq    %r15, %r14
    jle     .Lvector_loop

.Lvector_done:
    # scalar remainder: while j <= i
    cmpq    %rbx, %r14
    jg      .Lscalar_done

.Lscalar_loop:
    movsd   (%r13, %r14, 8), %xmm0
    movsd   (%rdx, %r14, 8), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm4

    incq    %r14
    cmpq    %rbx, %r14
    jle     .Lscalar_loop

.Lscalar_done:
    # Horizontal sum of ymm1 and add to xmm4
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1   # xmm1 = [low0+high0, low1+high1]
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1 = [sum, sum]
    vaddsd  %xmm1, %xmm4, %xmm4   # xmm4 += sum

    # y[i] = sum
    movsd   %xmm4, (%rcx, %rbx, 8)

    # i++
    incq    %rbx
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
