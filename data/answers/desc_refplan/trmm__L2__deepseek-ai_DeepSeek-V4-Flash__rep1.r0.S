    .text
    .globl trmm
trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12

    # Prepare alpha broadcast (AVX)
    vbroadcastsd %xmm0, %ymm0

    # Compute n & -4 (vector count) into r12d
    movl    %esi, %r12d
    andl    $-4, %r12d

    # r9 = i = 0
    xorl    %r9d, %r9d

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # r8 = B + 8*n*i
    movq    %rcx, %r8
    imulq   %rsi, %r9          # r9 = i*n
    shlq    $3, %r9            # *8
    addq    %r9, %r8

    # For k = i+1
    leaq    1(%r9), %r11       # k = i+1 (using row offset for easier multiply)
    subq    %rsi, %r9          # restore r9 = original i (since r9 was i*n) - we'll keep i in r9 temporarily

    movq    %r9, %rcx          # save original i in rcx (now free)
    # r9 = i (actual integer), r11 = i+1

    movq    %rcx, %r9
    xorl    %r11d, %r11d
    leaq    1(%r9), %r11

.Lk_loop:
    cmpq    %rdi, %r11
    jge     .Lscale

    # Compute address of A[k][i]
    movq    %r11, %rax
    imulq   %rdi, %rax         # k*m
    addq    %r9, %rax          # + i
    leaq    (%rdx,%rax,8), %rax # A + 8*(k*m+i)

    # Broadcast A[k][i]
    vbroadcastsd (%rax), %ymm2

    # Compute address of B[k][0] = rcx + 8*n*k
    movq    %r11, %r10
    imulq   %rsi, %r10         # k*n
    shlq    $3, %r10
    leaq    (%rcx,%r10), %r10  # note: rcx still points to original B

    # Vector part j = 0 .. r12-1
    xorl    %ebx, %ebx         # j = 0

.Lvec_loop:
    cmpl    %r12d, %ebx
    jge     .Lscalar_tail

    vmovupd (%r8,%rbx,8), %ymm3      # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4      # A[k][i] * B[k][j]
    vaddpd  %ymm4, %ymm3, %ymm3      # +=
    vmovupd %ymm3, (%r8,%rbx,8)

    addl    $4, %ebx
    jmp     .Lvec_loop

.Lscalar_tail:
    cmpq    %rsi, %rbx
    jge     .Lk_done

.Lscalar_loop:
    movq    (%r8,%rbx,8), %xmm3
    movq    (%r10,%rbx,8), %xmm4
    vcvtsi2sd? # instead use scalar double operations
    vmovsd  (%r8,%rbx,8), %xmm3, %xmm3   # B[i][j]
    vmovsd  (%r10,%rbx,8), %xmm4, %xmm4   # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    cmp     %rsi, %rbx
    jl      .Lscalar_loop

.Lk_done:
    incq    %r11
    jmp     .Lk_loop

.Lscale:
    # Multiply row i by alpha
    xorl    %ebx, %ebx
.Lscale_vec:
    cmpl    %r12d, %ebx
    jge     .Lscale_tail
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addl    $4, %ebx
    jmp     .Lscale_vec

.Lscale_tail:
    cmpq    %rsi, %rbx
    jge     .Lnext_row
.Lscale_scalar:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    cmp     %rsi, %rbx
    jl      .Lscale_scalar

.Lnext_row:
    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
