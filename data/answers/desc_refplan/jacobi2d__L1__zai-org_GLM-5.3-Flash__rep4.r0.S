# jacobi2d - 2D Jacobi stencil, two half-steps per time step.
# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps -> rdi, n -> rsi, A -> rdx, B -> rcx

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    push    rbx
    push    r12
    push    r13

    add     rdi, rdi                # 2 * tsteps half-steps
    lea     r13, [rsi - 1]          # n - 1 (used for row bound and scalar bound)
    vbroadcastsd ymm15, [rip + .Ltwo_tenths]

.Lhalf:
    # rdx = source array, rcx = destination array for this half-step
    lea     r10, [rdx + rsi*8]      # source row i = 1
    mov     rbx, rdx                # source row i-1 = 0
    lea     r12, [r10 + rsi*8]      # source row i+1 = 2
    lea     r11, [rcx + rsi*8]      # destination row i = 1
    mov     r8, 1                   # row index i
    lea     rax, [rsi - 2]
    and     rax, -4
    inc     rax                     # end of vector part: 1 + ((n-2) & -4)

.Lrow:
    mov     r9, 1                   # column index j
    cmp     r9, rax
    jae     .Lscal
.Lvec:
    vmovupd ymm0, [r10 + r9*8]            # A[i][j]
    vaddpd  ymm0, ymm0, [r10 + r9*8 - 8]  # + A[i][j-1]
    vaddpd  ymm0, ymm0, [r10 + r9*8 + 8]  # + A[i][j+1]
    vaddpd  ymm0, ymm0, [r12 + r9*8]      # + A[i+1][j]
    vaddpd  ymm0, ymm0, [rbx + r9*8]      # + A[i-1][j]
    vmulpd  ymm0, ymm0, ymm15             # * 0.2
    vmovupd [r11 + r9*8], ymm0
    add     r9, 4
    cmp     r9, rax
    jb      .Lvec
.Lscal:
    cmp     r9, r13                 # j < n - 1 ?
    jae     .Lrowend
.Lscloop:
    vmovsd  xmm0, [r10 + r9*8]            # A[i][j]
    vaddsd  xmm0, xmm0, [r10 + r9*8 - 8]  # + A[i][j-1]
    vaddsd  xmm0, xmm0, [r10 + r9*8 + 8]  # + A[i][j+1]
    vaddsd  xmm0, xmm0, [r12 + r9*8]      # + A[i+1][j]
    vaddsd  xmm0, xmm0, [rbx + r9*8]      # + A[i-1][j]
    vmulsd  xmm0, xmm0, xmm15             # * 0.2
    vmovsd  [r11 + r9*8], xmm0
    inc     r9
    cmp     r9, r13
    jb      .Lscloop
.Lrowend:
    lea     rbx, [rbx + rsi*8]      # advance row i-1
    lea     r10, [r10 + rsi*8]      # advance row i
    lea     r12, [r12 + rsi*8]      # advance row i+1
    lea     r11, [r11 + rsi*8]      # advance destination row
    inc     r8
    cmp     r8, r13                 # i < n - 1 ?
    jb      .Lrow

    # swap source and destination for the next half-step
    mov     rax, rdx
    mov     rdx, rcx
    mov     rcx, rax
    dec     rdi
    jnz     .Lhalf

    pop     r13
    pop     r12
    pop     rbx
    vzeroupper
    ret

    .section .rodata
    .align 8
.Ltwo_tenths:
    .double 0.2
