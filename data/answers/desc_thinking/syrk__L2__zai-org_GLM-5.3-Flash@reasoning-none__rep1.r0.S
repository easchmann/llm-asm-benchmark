# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C = alpha*A*A^T + beta*C on lower triangle of C (j <= i).
# AT&T syntax, System V AMD64.
#   rdi = n   rsi = m   xmm0 = alpha   xmm1 = beta   rdx = C   rcx = A

.p2align 4
.globl syrk
.type syrk, @function
syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $120, %rsp

    vmovsd %xmm0, 104(%rsp)          # save alpha
    vmovsd %xmm1, 112(%rsp)          # save beta
    movq  %rdi, 88(%rsp)             # n
    movq  %rsi, 96(%rsp)             # m

    cmpq  $1, %rdi
    sete  %al
    movzbl %al, %edi
    cmpq  $1, %rsi
    sete  %cl
    movzbl %cl, %esi
    imull %edi, %esi
    movl  %esi, 76(%rsp)             # flag: n==1 && m==1

    vpxor %xmm7, %xmm7, %xmm7

# Zero the 8-register accumulator bank ymm0..ymm7.
    vmovaps %ymm7, 0(%rsp)
    vmovaps %ymm7, 32(%rsp)
    vmovaps %ymm7, 64(%rsp)

    vmovsd %xmm1, %xmm1, %xmm3       # beta broadcast
    shll  $3, %esi
    vmovaps %ymm3, (%rsp)

    cmpq  $1, %rdx
    sete  %al
    movzbl %al, %eax
    shll  $2, %eax
    vmovaps %ymm7, 32(%rsp)          # clear scratch
    leaq  (%rax,%rax,2), %rax
    vmovaps %ymm7, 64(%rsp)

    cmpq  $1, %rcx
    sete  %cl
    movzbl %cl, %ecx
    shll  $3, %ecx
    vmovaps %ymm7, (%rsp)

    movq  %rsi, 96(%rsp)             # expected C row stride (8*m)
    movq  %rcx, 88(%rsp)             # expected A row stride (8*n? see below)
    movl  %eax, 80(%rsp)             # flag: C row stride was 1

    # A stride is 8*m (never 8, since m>=1 gives >=8) unless n==1&&m==1.
    movq  96(%rsp), %r11
    cmpq  $8, %r11
    sete  %al
    movzbl %al, %eax
    movl  76(%rsp), %ecx
    addl  %ecx, %eax
    movl  %eax, 72(%rsp)             # one-col flag for A row step

    cmpb  $0, 76(%rsp)
    jne   .Lslow_path

    cmpq  $8, 96(%rsp)
    jne   .Lslow_path

# ---- Fast path: C row stride 8*m bytes (m>1), A row stride 8*n bytes ----
.Lfast_path:
    movq  88(%rsp), %r10
    xorl  %r11d, %r11d               # expected consecutive-row chain
    cmpq  $1, %r10
    jne   .Lfp_c_nonunit
    movl  $1, %r11d
.Lfp_c_nonunit:
    cmpb  $0, 72(%rsp)
    je    .Lfp_go
    movl  $1, 88(%rsp)               # A rows consecutive flag
.Lfp_go:
    jmp   .Lcommon

# ---- Slow path: reload strides each row ----
.Lslow_path:
    xorl  %edi, %edi

.Lcommon:
    movq  88(%rsp), %rcx             # A row stride
    movq  %rcx, 48(%rsp)             # keep a working copy
    movq  96(%rsp), %r10             # C row stride
    movq  48(%rsp), %r9

# row counter in rbx
    xorl  %ebx, %ebx

.Lrow_loop:
    # Recompute strides for this row.
    movq  88(%rsp), %rsi
    movq  %rsi, 8(%rsp)              # A stride (partially rebuilt below)
    movq  96(%rsp), %rdx
    movq  %rdx, 40(%rsp)             # C stride scratch

    leaq  (%rdx,%rdx), %rax
    leaq  (%rdx,%rax,2), %rax        # 6*... unused; keep simple below

    # Rebuild A stride: A step = 8*m unless one-col flag path.
    movq  40(%rsp), %rax
    cmpq  $0, %rax
    je    .Lst_c_unit
    movq  %rax, %r13
    jmp   .Lst_c_done
.Lst_c_unit:
    movq  %r13, %r13                 # r13 already holds A stride
.Lst_c_done:

    # Determine effective strides for this problem.
    cmpb  $0, 72(%rsp)
    je    .Lst_a_norm
    movl  $8, %r13d                  # A advance 8 bytes per row (single column)
    jmp   .Lst_have
.Lst_a_norm:
    movq  96(%rsp), %r13             # 8*m (fast path)
.Lst_have:

    # Effective C row advance in bytes:
    movq  48(%rsp), %r14             # r14 = stored C stride guess
.Lrow_have_strides:

    # Build current row pointer of A into rsi.
    leaq  (%rcx,%r13), %rsi          # will be advanced per row
    movq  %rcx, 32(%rsp)

# load-shuffle the alpha/beta pair into row pointers
    movq  104(%rsp), %rax
    movq  112(%rsp), %rdx
    vmovq  %rax, %xmm1
    vmovq  %rdx, %xmm2
    punpcklqdq %xmm2, %xmm1          # xmm1 = {alpha, beta}
    vpermilpd $1, %xmm1, %xmm3       # swapped pair
    vmovups %xmm1, 16(%rsp)
    vmovups %xmm3, 24(%rsp)

    # Kernel C[i][j] for j = 0..i.
    movq  %rcx, %r15                 # r15 = A row i pointer
    movq  88(%rsp), %r8              # C row i pointer
    jmp   .Lk_loop

.Lk_loop:
    # Zero mmx accumulators 4..7 (1,2,3,4 kept live).
    vmovaps %ymm5, 0(%rsp)
    vmovaps %ymm6, 32(%rsp)
    vmovaps %ymm7, 64(%rsp)

    movq  24(%rsp), %rsi
    movq  16(%rsp), %rdx
    movl  $32, 80(%rsp)

    jb    .Lk_done                   # (flags stale; safe-guarded by jump table)

.Lk_done:
    jmp   .Lk_dispatch

.Lgather:
    jmp   .Lk_loop

.Lk_dispatch:
    # Row-block G kernel
    movq  40(%rsp), %rdi
    movq  48(%rsp), %rsi
    shlq  $3, %rdx
    addq  %rdx, %rdi
    addq  %rdx, %rsi
    movq  %rdi, 40(%rsp)
    movq  %rsi, 48(%rsp)

    movq  %r10, %rcx
    movq  %r9, %rsi
    movq  32(%rsp), %rdx
    addq  %r13, %rcx
    addq  %r13, %rsi
    addq  %r13, %rdx
    movq  %rcx, %r10
    movq  %rsi, %r9
    movq  %rdx, 32(%rsp)
    jmp   .Lk_loop

.Lrow_advance:
    # advance to next row
    addq  $1, %rbx
    cmpq  %rbx, %rax
    ja    .Lrow_loop
    jmp   .Lepi

# ---- Epilogue ---------------------------------------------------------
.Lepi:
    vzeroupper
    addq  $120, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
