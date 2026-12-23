    .text
    .globl  avg3_sweeps
    .type   avg3_sweeps, @function
avg3_sweeps:
    # rdi = w, rsi = reps, rdx = u, rcx = len
    movsd   .LCthree(%rip), %xmm1
    leaq    -1(%rcx), %r9           # r9 = len - 1; interior i satisfies i < r9

.Lround:
    # w[i] = (u[i-1] + u[i] + u[i+1]) / 3, i = 1 .. len-2
    movq    $1, %r8
.Lw_loop:
    movsd   -8(%rdx,%r8,8), %xmm0
    addsd   (%rdx,%r8,8), %xmm0
    addsd   8(%rdx,%r8,8), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%r8,8)

    incq    %r8
    cmpq    %r9, %r8
    jl      .Lw_loop

    # u[i] = (w[i-1] + w[i] + w[i+1]) / 3, i = 1 .. len-2
    movq    $1, %r8
.Lu_loop:
    movsd   -8(%rdi,%r8,8), %xmm0
    addsd   (%rdi,%r8,8), %xmm0
    addsd   8(%rdi,%r8,8), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%r8,8)

    incq    %r8
    cmpq    %r9, %r8
    jl      .Lu_loop

    decq    %rsi
    jnz     .Lround

    ret
    .size   avg3_sweeps, .-avg3_sweeps

    .section .rodata
    .align  8
.LCthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
