# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# System V AMD64 args:
#   n     -> rdi
#   alpha -> xmm0
#   beta  -> xmm1
#   A     -> rsi
#   B     -> rdx
#   tmp   -> rcx
#   x     -> r8
#   y     -> r9
#
# AVX2 (no FMA mnemonics; uses vmulpd/vaddpd to avoid FMA operand-order
# ambiguity in AT&T syntax), no AVX-512, no external calls.

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # --- argument setup ---
        movq    %rdi, %rbx              # rbx = n
        movq    %rbx, %r13              # r13 = rows remaining (counts down from n)
        movq    %rbx, %r14
        shlq    $3, %r14                # r14 = n*8 (row stride in bytes for A and B)
        andq    $-4, %rbx               # rbx = n & ~3
        shlq    $3, %rbx                # rbx = (n & ~3)*8
        movq    %rbx, %r15              # r15 = byte count covered by vector part
        movq    %r8, %r12               # r12 = x base pointer
        # rsi = A row ptr, rdx = B row ptr, rcx = tmp ptr, r9 = y ptr (as passed)

.Lrow:                                  # ---- one iteration per row i ----
        vxorpd  %ymm2, %ymm2, %ymm2     # accA = 0
        vxorpd  %ymm3, %ymm3, %ymm3     # accB = 0

        # --- vector part: 4 doubles per iteration ---
        xorl    %eax, %eax              # rax = byte offset j within row
.Lvec:
        cmpq    %r15, %rax
        jae     .Lvecdone
        vmovupd (%r12,%rax), %ymm4      # xv   = x[j..j+3]
        vmovupd (%rsi,%rax), %ymm5      # Arow = A[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # Arow * xv
        vaddpd  %ymm5, %ymm2, %ymm2     # accA += Arow * xv
        vmovupd (%rdx,%rax), %ymm5      # Brow = B[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # Brow * xv
        vaddpd  %ymm5, %ymm3, %ymm3     # accB += Brow * xv
        addq    $32, %rax
        jmp     .Lvec
.Lvecdone:

        # --- scalar tail: n mod 4 remaining elements ---
.Ltail:
        cmpq    %r14, %rax
        jae     .Ltaildone
        vmovsd  (%r12,%rax), %xmm4      # x[j]
        vmovsd  (%rsi,%rax), %xmm5      # A[i][j]
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2     # accA lane0 += A[i][j]*x[j]
        vmovsd  (%rdx,%rax), %xmm5      # B[i][j]
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3     # accB lane0 += B[i][j]*x[j]
        addq    $8, %rax
        jmp     .Ltail
.Ltaildone:

        # --- horizontal reduction of accA -> xmm2 (dotA in lane 0) ---
        vextractf128 $1, %ymm2, %xmm4   # xmm4 = lanes {2,3}
        vaddpd  %xmm4, %xmm2, %xmm2     # xmm2 = {0+2, 1+3}
        vunpckhpd %xmm2, %xmm2, %xmm5   # xmm5 = {1+3, 1+3}
        vaddsd  %xmm5, %xmm2, %xmm2     # dotA  = sum of all 4 lanes

        # --- horizontal reduction of accB -> xmm3 (dotB in lane 0) ---
        vextractf128 $1, %ymm3, %xmm6   # xmm6 = lanes {2,3}
        vaddpd  %xmm6, %xmm3, %xmm3     # xmm3 = {0+2, 1+3}
        vunpckhpd %xmm3, %xmm3, %xmm7   # xmm7 = {1+3, 1+3}
        vaddsd  %xmm7, %xmm3, %xmm3     # dotB  = sum of all 4 lanes

        # --- store tmp[i] ---
        vmovsd  %xmm2, (%rcx)           # tmp[i] = dotA

        # --- y[i] = alpha*dotA + beta*dotB ---
        vmulpd  %xmm0, %xmm2, %xmm4     # alpha * dotA
        vmulpd  %xmm1, %xmm3, %xmm5     # beta * dotB
        vaddpd  %xmm5, %xmm4, %xmm4     # alpha*dotA + beta*dotB
        vmovsd  %xmm4, (%r9)            # y[i]

        # --- advance row pointers, next row ---
        addq    %r14, %rsi              # next A row
        addq    %r14, %rdx              # next B row
        addq    $8, %rcx                # next tmp element
        addq    $8, %r9                 # next y element
        decq    %r13
        jne     .Lrow

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   gesummv, .-gesummv
