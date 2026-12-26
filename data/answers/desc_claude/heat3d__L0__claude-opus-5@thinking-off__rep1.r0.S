    .section .rodata
    .align 8
.Lconst_eighth:
    .double 0.125
.Lconst_two:
    .double 2.0

    .text

# =====================================================================
# Macro: one full sweep  dst[interior] = stencil(src)
#
# Stack frame (set up by heat3d):
#    0(%rsp) tsteps remaining
#    8(%rsp) n
#   16(%rsp) A
#   24(%rsp) B
#   32(%rsp) jstride = n*8
#   40(%rsp) istride = n*n*8
#   48(%rsp) nm1 = n-1
#   56(%rsp) kcnt = n-2
#   64(%rsp) src base
#   72(%rsp) dst base
#   80(%rsp) i
#   88(%rsp) j
#
# ymm14 = 0.125 broadcast, ymm15 = 2.0 broadcast  (preserved)
#
# Pointer registers used inside the k loop:
#   r8  = &src[i][j][0]      (center row)
#   r9  = &src[i][j-1][0]
#   r10 = &src[i][j+1][0]
#   r11 = &src[i-1][j][0]
#   rbx = &src[i+1][j][0]
#   rdi = &dst[i][j][0]
#   rsi = k index, rcx = remaining count
# =====================================================================
.macro PASS id

    movq    $1, 80(%rsp)                 # i = 1
.Li_loop\id:
    mov     80(%rsp), %rax
    cmp     48(%rsp), %rax
    jge     .Lpass_end\id

    # byte offset of plane i   =  i * istride
    imul    40(%rsp), %rax               # rax = i*n*n*8
    mov     64(%rsp), %r12
    add     %rax, %r12                   # r12 = &src[i][0][0]
    mov     72(%rsp), %r13
    add     %rax, %r13                   # r13 = &dst[i][0][0]

    movq    $1, 88(%rsp)                 # j = 1
.Lj_loop\id:
    mov     88(%rsp), %rax
    cmp     48(%rsp), %rax
    jge     .Li_next\id

    imul    32(%rsp), %rax               # rax = j*n*8
    mov     40(%rsp), %r14               # istride
    mov     32(%rsp), %r15               # jstride

    lea     (%r12,%rax), %r8             # &src[i][j][0]
    lea     (%r13,%rax), %rdi            # &dst[i][j][0]
    mov     %r8, %r9
    sub     %r15, %r9                    # &src[i][j-1][0]
    mov     %r8, %r10
    add     %r15, %r10                   # &src[i][j+1][0]
    mov     %r8, %r11
    sub     %r14, %r11                   # &src[i-1][j][0]
    mov     %r8, %rbx
    add     %r14, %rbx                   # &src[i+1][j][0]

    xor     %rsi, %rsi                   # element index, k = 1 + rsi
    mov     56(%rsp), %rcx               # remaining = n-2

.Lk_vec\id:
    cmp     $4, %rcx
    jb      .Lk_scalar\id

    # center value c  at byte offset 8 + 8*rsi
    vmovupd 8(%r8,%rsi,8), %ymm0         # c
    vmulpd  %ymm15, %ymm0, %ymm1         # 2*c

    # term 1 : 0.125 * ((src[i+1][j][k] - 2c) + src[i-1][j][k])
    vmovupd 8(%rbx,%rsi,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  8(%r11,%rsi,8), %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2

    # term 2 : 0.125 * ((src[i][j+1][k] - 2c) + src[i][j-1][k])
    vmovupd 8(%r10,%rsi,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  8(%r9,%rsi,8), %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3

    # term 3 : 0.125 * ((src[i][j][k+1] - 2c) + src[i][j][k-1])
    vmovupd 16(%r8,%rsi,8), %ymm4        # k+1
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  0(%r8,%rsi,8), %ymm4, %ymm4  # k-1
    vmulpd  %ymm14, %ymm4, %ymm4

    vaddpd  %ymm3, %ymm2, %ymm5          # t1 + t2
    vaddpd  %ymm4, %ymm5, %ymm5          # + t3
    vaddpd  %ymm0, %ymm5, %ymm5          # + c
    vmovupd %ymm5, 8(%rdi,%rsi,8)

    add     $4, %rsi
    sub     $4, %rcx
    jmp     .Lk_vec\id

.Lk_scalar\id:
    test    %rcx, %rcx
    jz      .Lj_next\id

    vmovsd  8(%r8,%rsi,8), %xmm0         # c
    vmulsd  %xmm15, %xmm0, %xmm1         # 2*c

    vmovsd  8(%rbx,%rsi,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  8(%r11,%rsi,8), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2

    vmovsd  8(%r10,%rsi,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  8(%r9,%rsi,8), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3

    vmovsd  16(%r8,%rsi,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  0(%r8,%rsi,8), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4

    vaddsd  %xmm3, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  %xmm5, 8(%rdi,%rsi,8)

    inc     %rsi
    dec     %rcx
    jmp     .Lk_scalar\id

.Lj_next\id:
    mov     88(%rsp), %rax
    inc     %rax
    mov     %rax, 88(%rsp)
    jmp     .Lj_loop\id

.Li_next\id:
    mov     80(%rsp), %rax
    inc     %rax
    mov     %rax, 80(%rsp)
    jmp     .Li_loop\id

.Lpass_end\id:
.endm

# =====================================================================
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Vectorized over k, the contiguous index.  Every AVX lane executes the
# same sequence of scalar FP operations in the same order as the
# reference C code, so the results are bit-for-bit identical.
# =====================================================================
    .globl heat3d
    .type heat3d, @function
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $104, %rsp

    mov     %rdi, 0(%rsp)                # tsteps
    mov     %rsi, 8(%rsp)                # n
    mov     %rdx, 16(%rsp)               # A
    mov     %rcx, 24(%rsp)               # B

    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, 32(%rsp)               # jstride = n*8

    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, 40(%rsp)               # istride = n*n*8

    lea     -1(%rsi), %rax
    mov     %rax, 48(%rsp)               # n-1

    lea     -2(%rsi), %rax
    mov     %rax, 56(%rsp)               # n-2

    # n >= 3 guaranteed, but be safe: nothing to do if n < 3
    cmp     $3, %rsi
    jl      .Lexit

    vbroadcastsd .Lconst_eighth(%rip), %ymm14
    vbroadcastsd .Lconst_two(%rip), %ymm15

.Ltime_loop:
    # ---- pass 1 : B = stencil(A) ----
    mov     16(%rsp), %rax
    mov     %rax, 64(%rsp)               # src = A
    mov     24(%rsp), %rax
    mov     %rax, 72(%rsp)               # dst = B
    PASS 1

    # ---- pass 2 : A = stencil(B) ----
    mov     24(%rsp), %rax
    mov     %rax, 64(%rsp)               # src = B
    mov     16(%rsp), %rax
    mov     %rax, 72(%rsp)               # dst = A
    PASS 2

    mov     0(%rsp), %rax
    dec     %rax
    mov     %rax, 0(%rsp)
    jnz     .Ltime_loop

.Lexit:
    add     $104, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    vzeroupper
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
