# void heat3d(long tsteps, long n, double *A, double *B)
# x86-64 System V, GNU as, AT&T syntax.  AVX (no AVX-512).

    .text
    .globl heat3d
    .type  heat3d, @function

# ---------------------------------------------------------------------------
# Sweep macro: one full stencil pass  dst(i,j,k) <- f(src).
#   on entry: %rdi = src base, %rsi = dst base (both clobbered)
#   preserves %rbx, %rbp, %r12-%r15 (pushed/popped inside)
#   uses constants: %ymm8 = {2.0 x4}, %ymm9 = {0.125 x4}
#   inner clobber: %rax %rcx %rdx %rsi %rdi %rbp %rbx %r12-%r15 %r8-%r11
#                   %ymm0-%ymm7
# ---------------------------------------------------------------------------
.macro HEATSWEEP
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    sub  %rdi, %rsi              # %rsi = delta = dst - src (bytes)
    mov  %r13, %rbp              # %rbp = n   (outer n still in %r13)
    mov  %rbp, %rbx
    shl  $3, %rbx                # %rbx = P1 = 8n      (one row, bytes)
    mov  %rbx, %r12
    imul %rbp, %r12              # %r12 = P2 = 8n*n    (one i-plane, bytes)
    mov  %rbp, %r13
    sub  $2, %r13                # %r13 = K = n-2      (last interior index)
    lea  -3(%r13), %r15          # %r15 = K-3          (vector-loop limit)
    mov  $1, %ebp                # i = 1

.Li_\@:
    # ---- row pointers for (i, j=1) -----------------------------------------
    mov  %rbp, %r8
    imul %r12, %r8               # r8  = i*P2
    mov  %r8, %r9                # plane i-1 base
    mov  %r8, %r10               # plane i+1 base
    mov  %r8, %r11               # row j-1 base (j=1 -> j-1 = 0)
    lea  (%r8,%rbx,2), %rdx      # row j+1 base (j=1 -> j+1 = 2)
    add  %rbx, %r8               # center row (i, j=1)
    add  %rdi, %r8
    sub  %r12, %r9
    add  %rbx, %r9
    add  %rdi, %r9               # r9  = row (i-1, 1)
    add  %r12, %r10
    add  %rbx, %r10
    add  %rdi, %r10              # r10 = row (i+1, 1)
    add  %rdi, %r11              # r11 = row (i, j-1)
    add  %rdi, %rdx              # rdx = row (i, j+1)
    lea  (%r8,%rsi), %rcx        # rcx = dst row (i, 1) = src row + delta

    mov  $1, %r14d               # j = 1
.Lj_\@:
    mov  $1, %eax                # k = 1

.Lkv_\@:                         # ---- vector loop: 4 k-values at a time ----
    cmp  %r15, %rax              # k <= K-3 ?
    jg   .Lks_\@
    vmovupd   8(%r8,%rax,8), %ymm0      # A(i,j,k+1)
    vmovupd   (%r8,%rax,8),  %ymm1      # A(i,j,k)
    vmovupd  -8(%r8,%rax,8), %ymm2      # A(i,j,k-1)
    vmovupd   (%r10,%rax,8), %ymm3      # A(i+1,j,k)
    vmovupd   (%r9,%rax,8),  %ymm4      # A(i-1,j,k)
    vmovupd   (%rdx,%rax,8), %ymm5      # A(i,j+1,k)
    vmovupd   (%r11,%rax,8), %ymm6      # A(i,j-1,k)

    vmulpd %ymm1, %ymm8, %ymm7          # 2*c
    # term (i): 0.125 * ((A(i+1) - 2c) + A(i-1))
    vsubpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm4, %ymm3, %ymm3
    vmulpd %ymm9, %ymm3, %ymm3
    # term (j): 0.125 * ((A(j+1) - 2c) + A(j-1))
    vsubpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd %ymm9, %ymm5, %ymm5
    # term (k): 0.125 * ((A(k+1) - 2c) + A(k-1))
    vsubpd %ymm7, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm9, %ymm0, %ymm0
    # result: ((t_i + t_j) + t_k) + A(i,j,k)
    vaddpd %ymm5, %ymm3, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7
    vaddpd %ymm1, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax,8)

    add  $4, %rax
    jmp  .Lkv_\@

.Lks_\@:                         # ---- scalar tail ----
    cmp  %r13, %rax              # k <= K ?
    jg   .Lke_\@
    vmovsd  8(%r8,%rax,8), %xmm0
    vmovsd  (%r8,%rax,8),  %xmm1
    vmovsd -8(%r8,%rax,8), %xmm2
    vmovsd  (%r10,%rax,8), %xmm3
    vmovsd  (%r9,%rax,8),  %xmm4
    vmovsd  (%rdx,%rax,8), %xmm5
    vmovsd  (%r11,%rax,8), %xmm6

    vmulsd %xmm1, %xmm8, %xmm7          # 2*c
    vsubsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm4, %xmm3, %xmm3
    vmulsd %xmm9, %xmm3, %xmm3          # t_i
    vsubsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm9, %xmm5, %xmm5          # t_j
    vsubsd %xmm7, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm9, %xmm0, %xmm0          # t_k
    vaddsd %xmm5, %xmm3, %xmm7
    vaddsd %xmm0, %xmm7, %xmm7
    vaddsd %xmm1, %xmm7, %xmm7
    vmovsd %xmm7, (%rcx,%rax,8)

    inc  %rax
    jmp  .Lks_\@
.Lke_\@:
    # ---- advance all six row pointers to the next j ----
    add  %rbx, %r8
    add  %rbx, %r9
    add  %rbx, %r10
    add  %rbx, %r11
    add  %rbx, %rdx
    add  %rbx, %rcx
    inc  %r14
    cmp  %r13, %r14
    jle  .Lj_\@

    inc  %rbp                     # i++
    cmp  %r13, %rbp
    jle  .Li_\@

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
.endm

# ---------------------------------------------------------------------------
heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12              # tsteps
    mov  %rsi, %r13              # n
    mov  %rdx, %r14              # A
    mov  %rcx, %r15              # B

    vmovapd .Ltwo(%rip),  %ymm8  # {2.0, 2.0, 2.0, 2.0}
    vmovapd .Lc125(%rip), %ymm9  # {0.125, 0.125, 0.125, 0.125}

    xor  %ebx, %ebx              # t = 0
.Ltime:
    mov  %r14, %rdi              # src = A
    mov  %r15, %rsi              # dst = B
    HEATSWEEP                    # B <- f(A)

    mov  %r15, %rdi              # src = B
    mov  %r14, %rsi              # dst = A
    HEATSWEEP                    # A <- f(B)

    inc  %rbx
    cmp  %r12, %rbx
    jb   .Ltime

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
.size heat3d, .-heat3d

# ---------------------------------------------------------------------------
    .section .rodata
    .align 32
.Ltwo:
    .double 2.0, 2.0, 2.0, 2.0
.Lc125:
    .double 0.125, 0.125, 0.125, 0.125
