# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# GNU assembler, AT&T syntax, System V x86-64.
# tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx.
#
# Each iteration performs two half-steps: first A -> B, then B -> A,
# swapping %rdx/%rcx between half-steps.
#
# Register usage:
#   %rdi  remaining half-steps
#   %rsi  n
#   %rdx/%rcx  current source / destination matrix (swapped each half-step)
#   %r10  source row i
#   %rbx  source row i-1
#   %r12  source row i+1
#   %r11  destination row i
#   %r8   row index i
#   %r9   column index j
#   %rax  end of vector part, then n-1 (scalar limit)
#   %ymm15  0.2 broadcast
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12
    add     %rdi, %rdi              # 2 * tsteps half-steps
    vbroadcastsd .LC0(%rip), %ymm15 # ymm15 = 0.2 (all lanes)

.half:
    # Row pointers: source row 1, its neighbours, destination row 1.
    lea     (%rdx,%rsi,8), %r10     # src row 1
    lea     (%r10,%rsi,8), %r12     # src row 2
    mov     %rdx, %rbx              # src row 0
    lea     (%rcx,%rsi,8), %r11     # dst row 1
    mov     $1, %r8                 # i = 1

.row:
    # Vector part bound: rax = 1 + ((n-2) & ~3), i.e. last block start + 4
    lea     -2(%rsi), %rax
    andq    $-4, %rax
    inc     %rax
    mov     $1, %r9                 # j = 1
    jmp     .vchk
.vloop:
    vmovupd (%r10,%r9,8), %ymm0     # centre  (j .. j+3)
    vmovupd -8(%r10,%r9,8), %ymm1   # left    (j-1 .. j+2)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1    # right   (j+1 .. j+4)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1     # down, row i+1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1     # up, row i-1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    add     $4, %r9
.vchk:
    cmp     %rax, %r9
    jb      .vloop

    # Scalar part for j in [rax_end, n-2]: rax = n - 1
    lea     -1(%rsi), %rax
    jmp     .schk
.sloop:
    vmovsd  (%r10,%r9,8), %xmm0     # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0   # left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0    # right
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0     # down
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0     # up
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    inc     %r9
.schk:
    cmp     %rax, %r9
    jb      .sloop

    # Advance all four row pointers by 8*n bytes; rax still holds n-1.
    lea     (%r10,%rsi,8), %r10
    lea     (%rbx,%rsi,8), %rbx
    lea     (%r12,%rsi,8), %r12
    lea     (%r11,%rsi,8), %r11
    inc     %r8
    cmp     %rax, %r8               # i < n-1 ?
    jb      .row

    # Swap source and destination for the next half-step.
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .half

    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size   jacobi2d, . - jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
