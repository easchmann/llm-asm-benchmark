# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes: y = alpha*A*x + beta*B*x
#   tmp is filled with A*x (as intermediate / scratch), then
#   each y[i] = alpha*tmp[i] + beta*dot(B_row_i, x).
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX / AVX2 (FMA), no AVX-512, no external calls.
#
# Register map (System V):
#   n     -> %rdi      alpha -> %xmm0     beta -> %xmm1
#   A     -> %rsi      B     -> %rdx      tmp  -> %rcx
#   x     -> %r8       y     -> %r9

    .text
    .globl  gesummv
    .type   gesummv, @function

# ---------------------------------------------------------------
# Macro: DOT row
#   Computes the dot product of the n-element row whose pointer is
#   in \row with the vector x (base in %rbp), where n is in %rbx.
#   Result (scalar double) is returned in %xmm0.
#   Clobbers: %rax, %rcx, %r10, %xmm0-%xmm7 (incl. ymm2,3,6,7)
#   NOTE: the 8-wide loop condition is (remaining >= 8); it
#   processes exactly 64 bytes of both arrays, so it never reads
#   past the end of the row / vector.
# ---------------------------------------------------------------
    .macro  DOT row
    mov     \row, %rax              # rax = running row pointer
    mov     %rbx, %rcx              # rcx = n (elements remaining)
    mov     %rbp, %r10              # r10 = running x pointer

    vpxor   %xmm4, %xmm4, %xmm4     # accumulator (scalar tail)
    vpxor   %xmm5, %xmm5, %xmm5     # accumulator (2-wide tail)
    vpxor   %ymm6, %ymm6, %ymm6     # accumulator (4-wide, upper block)
    vpxor   %ymm7, %ymm7, %ymm7     # accumulator (4-wide, lower block)

.Lvec\@:
    cmp     $8, %rcx                # need 8 doubles for a full block
    jb      .Lmid\@
    vmovupd (%rax), %ymm2
    vmovupd (%r10), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm7     # acc7 += row*x  (doubles 0..3)
    vmovupd 32(%rax), %ymm2
    vmovupd 32(%r10), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm6     # acc6 += row*x  (doubles 4..7)
    add     $64, %rax
    add     $64, %r10
    sub     $8, %rcx
    jmp     .Lvec\@

.Lmid\@:
    cmp     $2, %rcx
    jb      .Lscl\@
    vmovupd (%rax), %xmm2
    vmovupd (%r10), %xmm3
    vfmadd231pd %xmm3, %xmm2, %xmm5     # acc5 += row*x  (2 doubles)
    add     $16, %rax
    add     $16, %r10
    sub     $2, %rcx

.Lscl\@:
    test    %rcx, %rcx
    jz      .Lcomb\@
.LsclL\@:
    vmovsd  (%r10), %xmm3
    vfmadd231sd (%rax), %xmm3, %xmm4    # acc4 += row[j]*x[j]
    add     $8, %rax
    add     $8, %r10
    dec     %rcx
    jnz     .LsclL\@

.Lcomb\@:
    vextractf128 $1, %ymm7, %xmm2
    vaddpd  %xmm2, %xmm7, %xmm7         # reduce acc7
    vextractf128 $1, %ymm6, %xmm2
    vaddpd  %xmm2, %xmm6, %xmm6         # reduce acc6
    vaddpd  %xmm7, %xmm6, %xmm6
    vaddpd  %xmm5, %xmm6, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4         # total partial sums in xmm4
    vhaddpd %xmm4, %xmm4, %xmm0         # horizontal add -> xmm0 = dot
    .endm

# ---------------------------------------------------------------
# gesummv
# ---------------------------------------------------------------
gesummv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14

    # Register assignment inside the function:
    #   %rbx = n
    #   %rbp = x (base pointer)
    #   %r12 = y (running pointer)
    #   %r13 = tmp (running pointer)
    #   %r14 = tmp (base pointer)
    #   %rsi = running row pointer of A
    #   %rdx = running row pointer of B
    #   %r8  = row counter
    #   %xmm15 = alpha, %xmm14 = beta
    mov     %rdi, %rbx
    mov     %r8,  %rbp              # x
    mov     %r9,  %r12              # y
    mov     %rcx, %r13              # tmp
    mov     %rcx, %r14              # tmp (base)
    vmovapd %xmm0, %xmm15           # alpha
    vmovapd %xmm1, %xmm14           # beta

    # -------- Pass 1: tmp[i] = dot(A row i, x) --------
    mov     %rbx, %r8
.Lfill:
    DOT     %rsi
    vmovsd  %xmm0, (%r13)
    lea     (%rsi,%rbx,8), %rsi     # advance to next row of A
    add     $8, %r13
    dec     %r8
    jnz     .Lfill

    # -------- Pass 2: y[i] = alpha*tmp[i] + beta*dot(B row i, x) --------
    mov     %r14, %r13              # restart tmp at base
    mov     %rbx, %r8
.Lcalc:
    DOT     %rdx                    # xmm0 = dot(B row, x)
    vmovsd  (%r13), %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3    # xmm3 = alpha * tmp[i]
    vfmadd231sd %xmm0, %xmm14, %xmm3   # xmm3 += beta * dot
    vmovsd  %xmm3, (%r12)
    lea     (%rdx,%rbx,8), %rdx     # advance to next row of B
    add     $8, %r12
    add     $8, %r13
    dec     %r8
    jnz     .Lcalc

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gesummv, .-gesummv
