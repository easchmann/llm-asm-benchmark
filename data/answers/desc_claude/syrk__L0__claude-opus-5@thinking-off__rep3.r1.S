    .text
    .globl  syrk
    .type   syrk, @function

#------------------------------------------------------------------------------
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C   (n x n, row major)
#   rcx = A   (n x m, row major)
#
# Computes, for 0 <= j <= i < n:
#       C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
# Entries with j > i are untouched.
#
# Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512).
#------------------------------------------------------------------------------
#
# NOTE: callee-saved registers are pushed BEFORE %rbp is set from %rsp, so the
# negative %rbp-relative local slots below do not alias the saved registers.
#
# Stack frame (relative to %rbp):
#   -8   : n
#   -16  : m
#   -24  : C base
#   -32  : A base
#   -40  : n*8   (C row stride, bytes)
#   -48  : m*8   (A row stride, bytes)
#   -56  : i
#   -64  : &C[i*n]        (current C row)
#   -72  : &A[i*m]        (current A row)
#   -80  : j
#   -88  : jcount = i+1

    .equ    S_N,      -8
    .equ    S_M,      -16
    .equ    S_C,      -24
    .equ    S_A,      -32
    .equ    S_CS,     -40
    .equ    S_AS,     -48
    .equ    S_I,      -56
    .equ    S_CROW,   -64
    .equ    S_AROW,   -72
    .equ    S_J,      -80
    .equ    S_JCNT,   -88

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp
    sub     $128, %rsp

    test    %rdi, %rdi
    jle     .Lret
    test    %rsi, %rsi
    jle     .Lret

    mov     %rdi, S_N(%rbp)
    mov     %rsi, S_M(%rbp)
    mov     %rdx, S_C(%rbp)
    mov     %rcx, S_A(%rbp)
    lea     0(,%rdi,8), %rax
    mov     %rax, S_CS(%rbp)
    lea     0(,%rsi,8), %rax
    mov     %rax, S_AS(%rbp)

    vbroadcastsd    %xmm0, %ymm14           # alpha (kept live throughout)
    vbroadcastsd    %xmm1, %ymm15           # beta  (kept live throughout)

    movq    $0, S_I(%rbp)
    mov     %rdx, S_CROW(%rbp)              # &C[0]
    mov     %rcx, S_AROW(%rbp)              # &A[0]

#==============================================================================
# loop over i
#==============================================================================
.Li_loop:
    mov     S_I(%rbp), %rax
    inc     %rax
    mov     %rax, S_JCNT(%rbp)              # jcount = i+1
    movq    $0, S_J(%rbp)

#------------------------------------------------------------------------------
# Block of 4 j values at a time.
#   r12 = &A[(j+0)*m]   r13 = &A[(j+1)*m]
#   r14 = &A[(j+2)*m]   r15 = &A[(j+3)*m]
#   rbx = &A[i*m]  (walks)
#   rcx = k counter
#   rdi = &C[i*n + j]
#------------------------------------------------------------------------------
.Lj4_check:
    mov     S_JCNT(%rbp), %rax
    sub     S_J(%rbp), %rax
    cmp     $4, %rax
    jl      .Lj1_check

    # set up the four A row pointers
    mov     S_A(%rbp), %r12
    mov     S_J(%rbp), %rax
    imul    S_AS(%rbp), %rax
    add     %rax, %r12                      # &A[j*m]
    mov     S_AS(%rbp), %r8
    lea     (%r12,%r8), %r13
    lea     (%r13,%r8), %r14
    lea     (%r14,%r8), %r15

    mov     S_AROW(%rbp), %rbx              # &A[i*m]

    vxorpd  %ymm4, %ymm4, %ymm4             # acc j+0
    vxorpd  %ymm5, %ymm5, %ymm5             # acc j+1
    vxorpd  %ymm6, %ymm6, %ymm6             # acc j+2
    vxorpd  %ymm7, %ymm7, %ymm7             # acc j+3

    mov     S_M(%rbp), %rcx                 # k remaining

    # ---- 4 k at a time ----
    cmp     $4, %rcx
    jl      .Lk4_done
.Lk4_loop:
    vmovupd (%rbx), %ymm0                   # A[i, k..k+3]
    vmovupd (%r12), %ymm1
    vmovupd (%r13), %ymm2
    vmovupd (%r14), %ymm3
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm6, %ymm6
    vmovupd (%r15), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7
    add     $32, %rbx
    add     $32, %r12
    add     $32, %r13
    add     $32, %r14
    add     $32, %r15
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Lk4_loop
.Lk4_done:

    # horizontal reduce the four 256-bit accumulators into one ymm of 4 sums
    #   ymm4 = [a0 a1 a2 a3], ymm5 = [b0 b1 b2 b3], etc.
    vhaddpd %ymm5, %ymm4, %ymm0             # [a0+a1, b0+b1, a2+a3, b2+b3]
    vhaddpd %ymm7, %ymm6, %ymm1             # [c0+c1, d0+d1, c2+c3, d2+d3]
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm2   # [a0+a1, b0+b1, c0+c1, d0+d1]
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm3   # [a2+a3, b2+b3, c2+c3, d2+d3]
    vaddpd  %ymm3, %ymm2, %ymm8             # ymm8 = [dot0, dot1, dot2, dot3]

    # ---- leftover k (scalar, 0..3 iterations) ----
    test    %rcx, %rcx
    jz      .Lk_tail_done
.Lk_tail_loop:
    vmovsd  (%rbx), %xmm0
    vmovsd  (%r12), %xmm1
    vmovsd  (%r13), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm1, %xmm1           # [p0, p1]
    vmovsd  (%r14), %xmm2
    vmovsd  (%r15), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm3, %xmm3
    vunpcklpd %xmm3, %xmm2, %xmm2           # [p2, p3]
    vinsertf128 $1, %xmm2, %ymm1, %ymm1     # [p0,p1,p2,p3]
    vaddpd  %ymm1, %ymm8, %ymm8
    add     $8, %rbx
    add     $8, %r12
    add     $8, %r13
    add     $8, %r14
    add     $8, %r15
    dec     %rcx
    jnz     .Lk_tail_loop
.Lk_tail_done:

    # C[i*n+j .. +3] = beta*C + alpha*dots
    mov     S_CROW(%rbp), %rdi
    mov     S_J(%rbp), %rax
    lea     (%rdi,%rax,8), %rdi
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0            # beta*C
    vmulpd  %ymm14, %ymm8, %ymm1            # alpha*dot
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    add     $4, S_J(%rbp)
    jmp     .Lj4_check

#------------------------------------------------------------------------------
# Remaining j values, one at a time (0..3 of them).
#------------------------------------------------------------------------------
.Lj1_check:
    mov     S_J(%rbp), %rax
    cmp     S_JCNT(%rbp), %rax
    jge     .Lj_done

    mov     S_A(%rbp), %r12
    mov     %rax, %r8
    imul    S_AS(%rbp), %r8
    add     %r8, %r12                       # &A[j*m]
    mov     S_AROW(%rbp), %rbx              # &A[i*m]

    vxorpd  %ymm4, %ymm4, %ymm4
    mov     S_M(%rbp), %rcx

    cmp     $4, %rcx
    jl      .Ls_k4_done
.Ls_k4_loop:
    vmovupd (%rbx), %ymm0
    vmovupd (%r12), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $32, %rbx
    add     $32, %r12
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Ls_k4_loop
.Ls_k4_done:

    # reduce ymm4 -> xmm4 scalar
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4             # xmm4 = partial dot

    test    %rcx, %rcx
    jz      .Ls_tail_done
.Ls_tail_loop:
    vmovsd  (%rbx), %xmm0
    vmovsd  (%r12), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    add     $8, %rbx
    add     $8, %r12
    dec     %rcx
    jnz     .Ls_tail_loop
.Ls_tail_done:

    mov     S_CROW(%rbp), %rdi
    mov     S_J(%rbp), %rax
    vmovsd  (%rdi,%rax,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0            # beta*C
    vmulsd  %xmm14, %xmm4, %xmm1            # alpha*dot
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)

    incq    S_J(%rbp)
    jmp     .Lj1_check

#------------------------------------------------------------------------------
.Lj_done:
    # advance i
    mov     S_CROW(%rbp), %rax
    add     S_CS(%rbp), %rax
    mov     %rax, S_CROW(%rbp)
    mov     S_AROW(%rbp), %rax
    add     S_AS(%rbp), %rax
    mov     %rax, S_AROW(%rbp)

    incq    S_I(%rbp)
    mov     S_I(%rbp), %rax
    cmp     S_N(%rbp), %rax
    jl      .Li_loop

.Lret:
    vzeroupper
    mov     %rbp, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
