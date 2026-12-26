    .text
    .globl atax
    .type atax, @function
atax:
    # Arguments (SysV AMD64):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = x
    #   r8  = y
    #   r9  = tmp
    #
    # No callee-saved registers are modified, so no push/pop needed.

    # ---- Zero out y[0..n-1] ----
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Lzero_loop:
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lzero_loop

    # ---- Outer loop over rows i = 0..m-1 ----
    xorq    %r11, %r11            # r11 = i
.Louter:
    cmpq    %rdi, %r11
    jge     .Lend

    # rowptr (r10) = A + i*n*8
    movq    %r11, %r10
    imulq   %rsi, %r10
    leaq    (%rdx,%r10,8), %r10

    # ---- Compute dot = sum_j A[i,j]*x[j] ----
    xorpd   %xmm1, %xmm1          # xmm1 = accumulator
    xorq    %rax, %rax            # rax = j
.Ldot_loop:
    cmpq    %rsi, %rax
    jge     .Ldot_done
    movsd   (%r10,%rax,8), %xmm2
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    jmp     .Ldot_loop
.Ldot_done:
    movsd   %xmm1, (%r9,%r11,8)   # tmp[i] = dot

    # ---- y[j] += dot * A[i,j] for all j ----
    xorq    %rax, %rax            # rax = j
.Lupdate_loop:
    cmpq    %rsi, %rax
    jge     .Lupdate_done
    movsd   (%r10,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r8,%rax,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupdate_loop
.Lupdate_done:

    incq    %r11
    jmp     .Louter

.Lend:
    ret
    .size atax, .-atax
