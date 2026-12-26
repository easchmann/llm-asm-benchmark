    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved / non-volatile registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movsd   %xmm0, %xmm6        # alpha (caller-saved, but no calls made)
    movsd   %xmm1, %xmm7        # beta
    movq    %rdx, %r14          # r14 = C
    movq    %rcx, %r15          # r15 = A

    xorq    %r8, %r8            # i = 0
.Li_outer:
    cmpq    %r12, %r8
    jge     .Ldone

    # Compute i*n (not byte offset yet)
    movq    %r8, %r9
    imulq   %r12, %r9           # r9 = i * n

    # Scale C[i][0..i] by beta
    xorq    %r10, %r10          # j = 0
.Lj_scale:
    cmpq    %r8, %r10
    jg      .Lscale_done
    movq    %r9, %r11
    addq    %r10, %r11          # i*n + j
    shlq    $3, %r11            # byte offset
    leaq    (%r14, %r11), %rax  # address of C[i][j]
    movsd   (%rax), %xmm2
    mulsd   %xmm7, %xmm2        # C[i][j] *= beta
    movsd   %xmm2, (%rax)
    incq    %r10
    jmp     .Lj_scale
.Lscale_done:

    # Loop over k: 0 .. m-1
    xorq    %r10, %r10          # k = 0
.Lk_loop:
    cmpq    %r13, %r10
    jge     .Lk_done

    # factor = alpha * A[i*m + k]
    movq    %r8, %r11
    imulq   %r13, %r11          # i*m
    addq    %r10, %r11          # i*m + k
    shlq    $3, %r11
    leaq    (%r15, %r11), %rax  # address of A[i*m + k]
    movsd   (%rax), %xmm2       # aik
    mulsd   %xmm6, %xmm2        # alpha * aik
    movsd   %xmm2, %xmm5        # factor

    # Inner loop over j: 0 .. i
    xorq    %r11, %r11          # j = 0
.Lj_inner:
    cmpq    %r8, %r11
    jg      .Lj_inner_done

    # C[i][j] += factor * A[j*m + k]
    # Address of C[i][j]
    movq    %r9, %rbx
    addq    %r11, %rbx          # i*n + j
    shlq    $3, %rbx
    leaq    (%r14, %rbx), %rax  # C[i][j]

    # Address of A[j*m + k]
    movq    %r11, %rcx
    imulq   %r13, %rcx          # j*m
    addq    %r10, %rcx          # j*m + k
    shlq    $3, %rcx
    leaq    (%r15, %rcx), %rdx  # A[j][k]

    movsd   (%rdx), %xmm3       # A[j][k]
    mulsd   %xmm5, %xmm3        # factor * A[j][k]
    movsd   (%rax), %xmm4       # current C[i][j]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rax)

    incq    %r11
    jmp     .Lj_inner
.Lj_inner_done:
    incq    %r10
    jmp     .Lk_loop
.Lk_done:
    incq    %r8
    jmp     .Li_outer

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   syrk, .-syrk
