    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register use:
#   rdx  : pointer to the start of the current row of A
#   rcx  : x
#   r8   : y
#   r9   : tmp
#   rdi  : m
#   rsi  : n
#   r10  : i (row index)
#   r11  : row stride in bytes (n*8)
#   rbx  : n-1 (pair-loop bound; callee-saved, so it is pushed/popped)
#   rax  : j (column index)
#   xmm1 : tmp[i], broadcast to both lanes after the dot product

atax:
    pushq   %rbx

    # ---- y[0..n) = 0 ------------------------------------------------
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero2:
    leaq    2(%rax), %rbx
    cmpq    %rsi, %rbx
    ja      .Lzero1
    movupd  %xmm0, (%r8,%rax,8)
    addq    $2, %rax
    jmp     .Lzero2
.Lzero1:
    cmpq    %rsi, %rax
    jae     .Lzero_done
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero1
.Lzero_done:

    # ---- main loop over rows ---------------------------------------
    leaq    -1(%rsi), %rbx          # rbx = n - 1
    movq    %rsi, %r11
    shlq    $3, %r11                # r11 = n * 8 (row stride)
    xorl    %r10d, %r10d            # i = 0

.Lrow:
    cmpq    %rdi, %r10
    jge     .Ldone

    # tmp[i] = sum_j A[i][j] * x[j]
    xorpd   %xmm1, %xmm1
    xorl    %eax, %eax
.Ldot2:
    cmpq    %rbx, %rax              # while j < n-1 (j, j+1 both valid)
    jge     .Ldot1
    movupd  (%rdx,%rax,8), %xmm2
    movupd  (%rcx,%rax,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm1
    addq    $2, %rax
    jmp     .Ldot2
.Ldot1:
    cmpq    %rsi, %rax
    jge     .Ldot_done
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   (%rcx,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
.Ldot_done:
    # horizontal add of the two lanes -> low lane
    movapd  %xmm1, %xmm2
    unpckhpd %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9,%r10,8)     # tmp[i] = t
    unpcklpd %xmm1, %xmm1           # broadcast t to both lanes

    # y[j] += A[i][j] * t
    xorl    %eax, %eax
.Lupd2:
    cmpq    %rbx, %rax
    jge     .Lupd1
    movupd  (%rdx,%rax,8), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  (%r8,%rax,8), %xmm3
    addpd   %xmm2, %xmm3
    movupd  %xmm3, (%r8,%rax,8)
    addq    $2, %rax
    jmp     .Lupd2
.Lupd1:
    cmpq    %rsi, %rax
    jge     .Lupd_done
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r8,%rax,8), %xmm2
    movsd   %xmm2, (%r8,%rax,8)
.Lupd_done:

    addq    %r11, %rdx              # advance to next row of A
    incq    %r10
    jmp     .Lrow

.Ldone:
    popq    %rbx
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
