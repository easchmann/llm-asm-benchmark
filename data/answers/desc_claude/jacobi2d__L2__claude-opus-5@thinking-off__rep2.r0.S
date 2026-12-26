    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register plan (stable across the whole function):
#   r15 = tsteps counter
#   r14 = n
#   r13 = rowbytes = n*8
#   rbx = ncols = n-2   (number of interior columns)
#   r11 = A
#   r10 = B
#   ymm15 = { 0.2, 0.2, 0.2, 0.2 }
#
# Per-phase scratch (reloaded each phase, never holds long-lived state):
#   rdi = src base, rsi = dst base
#   r8  = i, r9 = i_end = n-1
#   rcx = src row i, rdx = dst row i, r12 = src row i-1, rax = src row i+1
#   rbp = k (interior column index 0..ncols-1), plus a byte offset in a temp

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    vbroadcastsd .LC02(%rip), %ymm15

    mov     %rdi, %r15              # tsteps
    mov     %rsi, %r14              # n
    lea     0(,%rsi,8), %r13        # rowbytes
    mov     %rdx, %r11              # A
    mov     %rcx, %r10              # B
    mov     %r14, %rbx
    sub     $2, %rbx                # ncols = n-2  (>= 1 since n >= 3)

.Ltstep_loop:
    # ---------------- Phase 1: B[i][j] = 0.2*(A center + 4 neighbors) ------
    mov     %r11, %rdi              # src = A
    mov     %r10, %rsi              # dst = B

    mov     $1, %r8                 # i = 1
    mov     %r14, %r9
    dec     %r9                     # i_end = n-1
.Lp1_row:
    cmp     %r9, %r8
    jge     .Lp1_done

    mov     %r8, %rax
    imul    %r13, %rax              # i*rowbytes
    lea     (%rdi,%rax), %rcx       # &src[i][0]
    lea     (%rsi,%rax), %rdx       # &dst[i][0]
    mov     %rcx, %r12
    sub     %r13, %r12              # &src[i-1][0]
    lea     (%rcx,%r13), %rax       # &src[i+1][0]

    xor     %rbp, %rbp              # k = 0

    # ---- vector body: 4 interior columns per iteration ----
    mov     %rbx, %rdi              # reuse rdi as loop bound scratch
    and     $-4, %rdi               # vector_end = ncols & ~3
    test    %rdi, %rdi
    jz      .Lp1_tail
.Lp1_vec:
    lea     8(,%rbp,8), %rsi        # byte offset of column (1+k)
    vmovupd (%rcx,%rsi), %ymm0      # center
    vaddpd  -8(%rcx,%rsi), %ymm0, %ymm0
    vaddpd  8(%rcx,%rsi), %ymm0, %ymm0
    vaddpd  (%r12,%rsi), %ymm0, %ymm0
    vaddpd  (%rax,%rsi), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rsi)
    add     $4, %rbp
    cmp     %rdi, %rbp
    jb      .Lp1_vec

.Lp1_tail:
    cmp     %rbx, %rbp
    jae     .Lp1_row_end
.Lp1_scalar:
    lea     8(,%rbp,8), %rsi
    vmovsd  (%rcx,%rsi), %xmm0
    vaddsd  -8(%rcx,%rsi), %xmm0, %xmm0
    vaddsd  8(%rcx,%rsi), %xmm0, %xmm0
    vaddsd  (%r12,%rsi), %xmm0, %xmm0
    vaddsd  (%rax,%rsi), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rsi)
    inc     %rbp
    cmp     %rbx, %rbp
    jb      .Lp1_scalar

.Lp1_row_end:
    # restore src/dst bases (rdi/rsi were used as scratch)
    mov     %r11, %rdi
    mov     %r10, %rsi
    inc     %r8
    jmp     .Lp1_row
.Lp1_done:

    # ---------------- Phase 2: A[i][j] = 0.2*(B center + 4 neighbors) ------
    mov     %r10, %rdi              # src = B
    mov     %r11, %rsi              # dst = A

    mov     $1, %r8                 # i = 1
    mov     %r14, %r9
    dec     %r9                     # i_end = n-1
.Lp2_row:
    cmp     %r9, %r8
    jge     .Lp2_done

    mov     %r8, %rax
    imul    %r13, %rax
    lea     (%rdi,%rax), %rcx       # &src[i][0]
    lea     (%rsi,%rax), %rdx       # &dst[i][0]
    mov     %rcx, %r12
    sub     %r13, %r12              # &src[i-1][0]
    lea     (%rcx,%r13), %rax       # &src[i+1][0]

    xor     %rbp, %rbp              # k = 0

    mov     %rbx, %rdi
    and     $-4, %rdi
    test    %rdi, %rdi
    jz      .Lp2_tail
.Lp2_vec:
    lea     8(,%rbp,8), %rsi
    vmovupd (%rcx,%rsi), %ymm0
    vaddpd  -8(%rcx,%rsi), %ymm0, %ymm0
    vaddpd  8(%rcx,%rsi), %ymm0, %ymm0
    vaddpd  (%r12,%rsi), %ymm0, %ymm0
    vaddpd  (%rax,%rsi), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rsi)
    add     $4, %rbp
    cmp     %rdi, %rbp
    jb      .Lp2_vec

.Lp2_tail:
    cmp     %rbx, %rbp
    jae     .Lp2_row_end
.Lp2_scalar:
    lea     8(,%rbp,8), %rsi
    vmovsd  (%rcx,%rsi), %xmm0
    vaddsd  -8(%rcx,%rsi), %xmm0, %xmm0
    vaddsd  8(%rcx,%rsi), %xmm0, %xmm0
    vaddsd  (%r12,%rsi), %xmm0, %xmm0
    vaddsd  (%rax,%rsi), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rsi)
    inc     %rbp
    cmp     %rbx, %rbp
    jb      .Lp2_scalar

.Lp2_row_end:
    mov     %r10, %rdi
    mov     %r11, %rsi
    inc     %r8
    jmp     .Lp2_row
.Lp2_done:

    dec     %r15
    jnz     .Ltstep_loop

    vzeroupper
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
