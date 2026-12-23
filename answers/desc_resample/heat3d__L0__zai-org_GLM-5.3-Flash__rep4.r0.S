# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
# 3D heat stencil (PolyBench-style), AT&T syntax, System V AMD64.
# Uses AVX (no AVX-512, no calls).  Per-lane FP operation order exactly
# mirrors the C expression, so results are bit-identical to the scalar
# reference (all constants 0.125 / 2.0 are powers of two):
#
#   t1 = ((A(i+1) - 2c) + A(i-1)) * 0.125
#   t2 = ((A(i,j+1) - 2c) + A(i,j-1)) * 0.125
#   t3 = ((A(i,j,k+1) - 2c) + A(i,j,k-1)) * 0.125
#   dst = ((t1 + t2) + t3) + c
#
# Row pointers are kept for the center, 4 stencil neighbours and the
# destination row; the k index lives in a scaled register, so all inner
# loop loads/stores are single-operand forms.
# ---------------------------------------------------------------------------

    .text
    .globl heat3d
    .type  heat3d, @function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp               # keep rsp 16-byte aligned

    mov     %rdx, (%rsp)            # save A
    mov     %rcx, 8(%rsp)           # save B
    mov     %rsi, %rbx              # rbx = n
    mov     %rdi, %r12              # r12 = tsteps

.Ltime:
    # ---- pass 1: A -> B ----
    mov     (%rsp), %rdi            # rdi = src = A
    mov     8(%rsp), %rsi           # rsi = dst = B
    lea     .Lret1(%rip), %r15
    jmp     .Lkernel
.Lret1:
    # ---- pass 2: B -> A ----
    mov     8(%rsp), %rdi           # rdi = src = B
    mov     (%rsp), %rsi            # rsi = dst = A
    lea     .Lret2(%rip), %r15
    jmp     .Lkernel
.Lret2:
    dec     %r12
    jnz     .Ltime
    jmp     .Ldone

# ---------------------------------------------------------------------------
# Kernel: one full stencil sweep.
#   rdi = src base, rsi = dst base, rbx = n, r15 = return address.
# Clobbers: rax, rcx, rdx, rsi, rdi, rbp, r8-r11, r13, r14, ymm0-y7.
# ---------------------------------------------------------------------------
.Lkernel:
    mov     %rbx, %r9
    dec     %r9                     # r9 = n - 1 (i/j loop limit)

    # Row pointers for (i=1, j=1): byte offset = (n*n + n) * 8
    mov     %rbx, %rax
    imul    %rbx, %rax              # n*n
    add     %rbx, %rax              # n*n + n
    shl     $3, %rax                # * 8 bytes
    lea     (%rdi,%rax), %rdx       # rdx = pC  (center row, src)
    lea     (%rsi,%rax), %rcx       # rcx = pD  (destination row)

    mov     %rbx, %rax
    shl     $3, %rax                # n*8 bytes
    lea     (%rdx,%rax), %r10       # r10 = pB1 (j+1 row)
    neg     %rax
    lea     (%rdx,%rax), %r11       # r11 = pB0 (j-1 row)
    neg     %rax
    imul    %rbx, %rax              # n*n*8 bytes
    lea     (%rdx,%rax), %rbp       # rbp = pA1 (i+1 row)
    neg     %rax
    lea     (%rdx,%rax), %rdi       # rdi = pA0 (i-1 row)

    mov     $1, %r8                 # r8 = i
.Li_loop:
    mov     $1, %rsi                # rsi = j
.Lj_loop:
    # m = n-2 ; mv = m >> 2 (4-lane blocks) ; sc = m & 3 (scalar tail)
    mov     %rbx, %rax
    sub     $2, %rax
    mov     %rax, %r14
    and     $3, %r14                # r14 = scalar tail count
    shr     $2, %rax
    mov     %rax, %r13              # r13 = vector block count
    mov     $1, %rax                # rax = k index

    test    %r13, %r13
    jz      .Lk_scal
.Lk_vec:
    vmovupd (%rdx,%rax,8), %ymm2        # c           = A(i,j,k..k+3)
    vaddpd  %ymm2, %ymm2, %ymm7         # 2c
    vmovupd 8(%rdx,%rax,8), %ymm1       # A(i,j,k+1)
    vmovupd -8(%rdx,%rax,8), %ymm0      # A(i,j,k-1)
    vmovupd (%rbp,%rax,8), %ymm3        # A(i+1,j,k)
    vmovupd (%rdi,%rax,8), %ymm4        # A(i-1,j,k)
    vmovupd (%r10,%rax,8), %ymm5        # A(i,j+1,k)
    vmovupd (%r11,%rax,8), %ymm6        # A(i,j-1,k)

    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  .LC125(%rip), %ymm3, %ymm3  # t1
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  .LC125(%rip), %ymm5, %ymm5  # t2
    vsubpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmulpd  .LC125(%rip), %ymm1, %ymm1  # t3
    vaddpd  %ymm5, %ymm3, %ymm0         # t1 + t2
    vaddpd  %ymm1, %ymm0, %ymm0         # + t3
    vaddpd  %ymm2, %ymm0, %ymm0         # + c
    vmovupd %ymm0, (%rcx,%rax,8)        # B(i,j,k..k+3)

    add     $4, %rax
    dec     %r13
    jnz     .Lk_vec

.Lk_scal:
    test    %r14, %r14
    jz      .Lrow_end
.Lscal:
    vmovsd  (%rdx,%rax,8), %xmm2        # c
    vaddsd  %xmm2, %xmm2, %xmm7         # 2c
    vmovsd  8(%rdx,%rax,8), %xmm1       # A(i,j,k+1)
    vmovsd  -8(%rdx,%rax,8), %xmm0      # A(i,j,k-1)
    vmovsd  (%rbp,%rax,8), %xmm3        # A(i+1,j,k)
    vmovsd  (%rdi,%rax,8), %xmm4        # A(i-1,j,k)
    vmovsd  (%r10,%rax,8), %xmm5        # A(i,j+1,k)
    vmovsd  (%r11,%rax,8), %xmm6        # A(i,j-1,k)

    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  .LC125(%rip), %xmm3, %xmm3  # t1
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LC125(%rip), %xmm5, %xmm5  # t2
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  .LC125(%rip), %xmm1, %xmm1  # t3
    vaddsd  %xmm5, %xmm3, %xmm0         # t1 + t2
    vaddsd  %xmm1, %xmm0, %xmm0         # + t3
    vaddsd  %xmm2, %xmm0, %xmm0         # + c
    vmovsd  %xmm0, (%rcx,%rax,8)        # B(i,j,k)

    inc     %rax
    dec     %r14
    jnz     .Lscal

.Lrow_end:
    # advance all row pointers to the next j ( + n*8 )
    lea     (%rdx,%rbx,8), %rdx
    lea     (%rcx,%rbx,8), %rcx
    lea     (%rbp,%rbx,8), %rbp
    lea     (%rdi,%rbx,8), %rdi
    lea     (%r10,%rbx,8), %r10
    lea     (%r11,%rbx,8), %r11
    inc     %rsi
    cmp     %r9, %rsi
    jb      .Lj_loop

    # pointers now sit at (i, n-1); move to (i+1, 1): + 2*n*8
    mov     %rbx, %rax
    shl     $4, %rax
    add     %rax, %rdx
    add     %rax, %rcx
    add     %rax, %rbp
    add     %rax, %rdi
    add     %rax, %r10
    add     %rax, %r11
    inc     %r8
    cmp     %r9, %r8
    jb      .Li_loop
    jmp     *%r15

.Ldone:
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.LC125:
    .double 0.125, 0.125, 0.125, 0.125
