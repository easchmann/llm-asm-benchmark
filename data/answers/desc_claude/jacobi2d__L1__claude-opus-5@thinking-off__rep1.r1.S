    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Locals (relative to rbp, which is established AFTER the callee-saved pushes):
#   -8   : tsteps remaining
#   -16  : n
#   -24  : A base
#   -32  : B base
#   -40  : return token for the shared sweep block (0 = phase1, 1 = phase2)
#   -48  : interior column count (n-2)
#   -56  : row stride in bytes (n*8)

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp              # frame pointer AFTER saves
    sub     $64, %rsp
    and     $-32, %rsp              # align (rbp still points at saved rbp)

    test    %rdi, %rdi
    jle     .Lepilogue
    cmp     $3, %rsi
    jl      .Lepilogue

    mov     %rdi, -8(%rbp)          # tsteps
    mov     %rsi, -16(%rbp)         # n
    mov     %rdx, -24(%rbp)         # A
    mov     %rcx, -32(%rbp)         # B

    mov     %rsi, %rax
    sub     $2, %rax
    mov     %rax, -48(%rbp)         # n-2 interior columns

    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, -56(%rbp)         # n*8 row stride

    vbroadcastsd .Lc02(%rip), %ymm15
    vmovsd       .Lc02(%rip), %xmm14

.Ltstep_loop:
    # ---------- Phase 1: read A, write B ----------
    mov     -24(%rbp), %r8          # src = A
    mov     -32(%rbp), %r9          # dst = B
    movq    $0, -40(%rbp)           # token 0
    jmp     .Lsweep
.Lphase1_ret:

    # ---------- Phase 2: read B, write A ----------
    mov     -32(%rbp), %r8          # src = B
    mov     -24(%rbp), %r9          # dst = A
    movq    $1, -40(%rbp)           # token 1
    jmp     .Lsweep
.Lphase2_ret:

    decq    -8(%rbp)
    jnz     .Ltstep_loop

.Lepilogue:
    vzeroupper
    mov     %rbp, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

# ======================================================================
# Shared stencil sweep.
#   in: r8 = src base, r9 = dst base
#   dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1]
#                    + src[i+1][j] + src[i-1][j])   for 1 <= i,j <= n-2
#   Returns by dispatching on the token at -40(%rbp).
# ======================================================================
.Lsweep:
    mov     -16(%rbp), %r10         # n
    mov     -56(%rbp), %r11         # stride = n*8
    mov     %r10, %r12
    sub     $1, %r12                # i limit (exclusive)
    mov     $1, %rbx                # i = 1

.Lrow_loop:
    cmp     %r12, %rbx
    jge     .Lsweep_ret

    mov     %rbx, %rax
    imul    %r10, %rax
    shl     $3, %rax                # i*n*8

    lea     (%r8,%rax), %r13        # center row: src + i*n
    lea     (%r9,%rax), %r14        # dst row:    dst + i*n
    mov     %r13, %r15
    sub     %r11, %r15              # up row:   src + (i-1)*n
    mov     %r13, %rcx
    add     %r11, %rcx              # down row: src + (i+1)*n

    mov     -48(%rbp), %rsi         # remaining interior columns
    mov     $8, %rdi                # byte offset of column j = 1

    # ---- vector body: 4 columns per iteration ----
    cmp     $4, %rsi
    jl      .Lcol_tail

.Lcol_vec:
    vmovupd (%r13,%rdi), %ymm0      # src[i][j]
    vmovupd -8(%r13,%rdi), %ymm1    # src[i][j-1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r13,%rdi), %ymm2     # src[i][j+1]
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%rcx,%rdi), %ymm3      # src[i+1][j]
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd (%r15,%rdi), %ymm4      # src[i-1][j]
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rdi)

    add     $32, %rdi
    sub     $4, %rsi
    cmp     $4, %rsi
    jge     .Lcol_vec

    # ---- scalar tail: 0..3 columns ----
.Lcol_tail:
    test    %rsi, %rsi
    jle     .Lrow_next

.Lcol_scalar:
    vmovsd  (%r13,%rdi), %xmm0
    vaddsd  -8(%r13,%rdi), %xmm0, %xmm0
    vaddsd  8(%r13,%rdi), %xmm0, %xmm0
    vaddsd  (%rcx,%rdi), %xmm0, %xmm0
    vaddsd  (%r15,%rdi), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rdi)

    add     $8, %rdi
    dec     %rsi
    jnz     .Lcol_scalar

.Lrow_next:
    inc     %rbx
    jmp     .Lrow_loop

.Lsweep_ret:
    cmpq    $0, -40(%rbp)
    je      .Lphase1_ret
    jmp     .Lphase2_ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2
