# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# Computes: y = alpha * (A*x) + beta * (B*x)
# tmp is used to hold the intermediate result A*x.

    .text
    .globl gesummv
    .type   gesummv, @function

# ---------------------------------------------------------------
# Macro: DOT row, acc
#   Computes dot product of the row whose base address is in
#   register %row with the vector x (%r8), accumulating into
#   ymm register number %acc.  Result ends up in the low double
#   of %xmm<acc>.
#   Clobbers: %r10, %r11, %ymm4, %ymm5 (and %acc).
# ---------------------------------------------------------------
.macro DOT row, acc
    vxorpd  %ymm\acc, %ymm\acc, %ymm\acc
    xorl    %r10d, %r10d                 # j = 0
    movq    %rdi, %r11
    andq    $-4, %r11                    # limit = n - (n % 4)
.Ldot_vec\@:
    cmpq    %r11, %r10
    jae     .dot_tail\@
    vmovupd (\row,%r10,8), %ymm4         # row[j .. j+3]
    vmovupd (%r8,%r10,8), %ymm5          # x[j .. j+3]
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm\acc, %ymm\acc
    addq    $4, %r10
    jmp     .Ldot_vec\@
.Ldot_tail\@:
    cmpq    %rdi, %r10
    jae     .dot_done\@
    vmovsd  (\row,%r10,8), %xmm4         # row[j]
    vmulsd  (%r8,%r10,8), %xmm4, %xmm4   # * x[j]
    vaddsd  %xmm4, %xmm\acc, %xmm\acc
    incq    %r10
    jmp     .Ldot_tail\@
.Ldot_done\@:
    vextractf128 $1, %ymm\acc, %xmm5     # lanes 2,3
    vaddpd  %xmm5, %xmm\acc, %xmm5       # {d0+d2, d1+d3}
    vhaddpd %xmm5, %xmm5, %xmm\acc       # total sum in low lane
.endm

# ---------------------------------------------------------------
# SysV argument registers:
#   %rdi = n        %xmm0 = alpha
#   %rsi = A        %xmm1 = beta
#   %rdx = B        %rcx  = tmp
#   %r8  = x        %r9   = y
# ---------------------------------------------------------------
gesummv:
    pushq   %rbx

    # ---------------- Phase 1: tmp[i] = A[i,:] . x ----------------
    movq    %rsi, %rax                   # %rax = current A row
    xorl    %ebx, %ebx                   # i = 0
.Lp1:
    DOT     %rax, 2                      # dot product into ymm2/xmm2
    vmovsd  %xmm2, (%rcx,%rbx,8)         # tmp[i] = result
    incq    %rbx
    leaq    (%rax,%rdi,8), %rax          # next row (row += n)
    cmpq    %rdi, %rbx
    jl      .Lp1

    # ------------- Phase 2: y[i] = alpha*tmp[i] + beta*(B[i,:].x) ------
    xorl    %ebx, %ebx                   # i = 0
    movq    %rdx, %rax                   # %rax = current B row
.Lp2:
    DOT     %rax, 2                      # B[i,:] . x  -> xmm2
    vmulsd  %xmm2, %xmm1, %xmm2          # beta * dot
    vmovsd  (%rcx,%rbx,8), %xmm3         # tmp[i] (= A[i,:] . x)
    vmulsd  %xmm3, %xmm0, %xmm3          # alpha * tmp[i]
    vaddsd  %xmm2, %xmm3, %xmm3          # sum
    vmovsd  %xmm3, (%r9,%rbx,8)          # y[i]
    incq    %rbx
    leaq    (%rax,%rdi,8), %rax          # next row (row += n)
    cmpq    %rdi, %rbx
    jl      .Lp2

    popq    %rbx
    ret

    .size   gesummv, .-gesummv
