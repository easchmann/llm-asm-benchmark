# x86-64 Linux, System V calling convention
# void heat3d(long tsteps, long n, double *A, double *B)

    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
.LC0:
    .double 0.125
    .previous

heat3d:
    # %rdi=tsteps, %rsi=n, %rdx=A, %rcx=B
    testq   %rdi, %rdi
    je      .Lend
    cmpq    $3, %rsi
    jl      .Lend

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B
    movq    %rdi, %r15          # tsteps

    # strides
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rbp          # stride_j = n*8
    movq    %r14, %rax
    imulq   %rbp, %rax
    movq    %rax, %r11          # stride_i = n*n*8  (r11 is callee-saved? No, r11 is caller-saved. Wait, r11 is NOT callee-saved. Only rbp, rbx, r12-r15 are callee-saved. So r11 is fine to use without saving.)

    # Actually, r11 is caller-saved. We don't need to save it. But we are already saving rbp, rbx, r12-r15. So r11 is free to use.

    leaq    -2(%r14), %rbx      # rbx = n-2

.Ltime:
    # Pass 1: B = f(A)
    movq    $1, %r8
.Li_A:
    movq    $1, %r9
.Lj_A:
    # baseA = A + i*stride_i + j*stride_j
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %r12, %rax
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax
    movq    %rax, %r10

    # baseB = B + i*stride_i + j*stride_j
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %r13, %rax
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax
    movq    %rax, %r11          # r11 = baseB (reusing r11, since stride_i is still in... wait, r11 was stride_i, now baseB. We need stride_i still. Let me save stride_i in a different reg.

    # Let me save stride_i in %r11 and use %r10 for baseB? No, r10=baseA.
    # Let me use %rax for baseB temporarily, and keep stride_i in %r11.
    # So don't overwrite r11.

    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %r13, %rax
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax
    # rax = baseB, keep in rax. r10 = baseA, r11 = stride_i, rbp = stride_j.

    movq    $1, %rax            # k
.Lk_A:
    cmpq    %rbx, %rax
    ja      .Lk_A_done

    movq    %rax, %rdx
    shlq    $3, %rdx            # rdx = k*8

    movsd   (%r10,%rdx), %xmm0
    movsd   (%r10,%rdx,-8), %xmm1
    movsd   (%r10,%rdx,8), %xmm2
    movsd   (%r10,%rdx,-8,%rbp), %xmm3
    movsd   (%r10,%rdx,8,%rbp), %xmm4
    movsd   (%r10,%rdx,-8,%r11), %xmm5
    movsd   (%r10,%rdx,8,%r11), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6
    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    addsd   %xmm6, %xmm7
    mulsd   .LC0(%rip), %xmm7

    # baseB is in the rax from before? No, rax was k. Let me recompute.
    # Actually, I overwrote rax with k. Let me save baseB in a register.
    # Let me save baseB in %r11? No, r11=stride_i.
    # Let me just recompute baseB:
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %r13, %rax
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax
    storesd %xmm7, (%rax,%rdx)

    incq    %rax
    jmp     .Lk_A
.Lk_A_done:
    incq    %r9
    cmpq    %rbx, %r9
    jle     .Lj_A
    incq    %r8
    cmpq    %rbx, %r8
    jle     .Li_A

    # Pass 2: A = f(B)
    movq    $1, %r8
.Li_B:
    movq    $1, %r9
.Lj_B:
    # baseB (input) = B + i*stride_i + j*stride_j
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %r13, %rax
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax
    movq    %rax, %r10          # r10 = baseB (input)

    # baseA (output) = A + i*stride_i + j*stride_j
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %r12, %rax
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax
    # rax = baseA (output)

    movq    $1, %rax            # k  -- conflict! rax is used for k AND baseA.
    # Let me use a different counter. Use %r8? No, r8=i. Use %r9? No, r9=j.
    # Let me use %rax for k, and recompute baseA each time (it's cheap).

.Lk_B:
    cmpq    %rbx, %rax
    ja      .Lk_B_done

    movq    %rax, %rdx
    shlq    $3, %rdx

    movsd   (%r10,%rdx), %xmm0
    movsd   (%r10,%rdx,-8), %xmm1
    movsd   (%r10,%rdx,8), %xmm2
    movsd   (%r10,%rdx,-8,%rbp), %xmm3
    movsd   (%r10,%rdx,8,%rbp), %xmm4
    movsd   (%r10,%rdx,-8,%r11), %xmm5
    movsd   (%r10,%rdx,8,%r11), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6
    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    addsd   %xmm6, %xmm7
    mulsd   .LC0(%rip), %xmm7

    # Recompute baseA (output):
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %r12, %rax
    movq    %r9, %rcx
    imulq   %rbp, %rcx
    addq    %rcx, %rax
    storesd %xmm7, (%rax,%rdx)

    incq    %rax
    jmp     .Lk_B
.Lk_B_done:
    incq    %r9
    cmpq    %rbx, %r9
    jle     .Lj_B
    incq    %r8
    cmpq    %rbx, %r8
    jle     .Li_B

    decq    %r15
    testq   %r15, %r15
    jne     .Ltime

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d
