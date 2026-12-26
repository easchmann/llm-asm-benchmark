    .text
    .globl jacobi2d
    .p2align 4

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B (System V)
#
# Register usage:
#   rbx  : pointer to source row i-1        (callee-saved)
#   r12  : pointer to source row i+1        (callee-saved)
#   r13  : row stride in bytes = 8*n        (callee-saved)
#   r10  : pointer to source row i
#   r11  : pointer to destination row i
#   r8   : row index i
#   r9   : column index j
#   rax  : loop bounds
#   rdi  : remaining half-steps (2 * tsteps)
#   rdx/rcx : source / destination base, swapped each half-step
#   ymm15 : 0.2 broadcast
jacobi2d:
    push %rbx
    push %r12
    push %r13

    lea  (%rdi,%rdi), %rdi          # 2 * tsteps half-steps
    mov  %rsi, %r13
    shl  $3, %r13                   # stride = 8 * n bytes
    vbroadcastsd .Lone_fifth(%rip), %ymm15

.Lhalf_step:
    # Set up row pointers for row i = 1.
    mov  %rdx, %r10
    add  %r13, %r10                 # source row 1
    mov  %r10, %rbx
    sub  %r13, %rbx                 # source row 0
    mov  %r10, %r12
    add  %r13, %r12                 # source row 2
    mov  %rcx, %r11
    add  %r13, %r11                 # destination row 1
    mov  $1, %r8                    # i = 1

.Lrow:
    # Vector part bound: 1 + ((n-2) & ~3)
    mov  %rsi, %rax
    sub  $2, %rax
    and  $-4, %rax
    add  $1, %rax
    mov  $1, %r9                    # j = 1
    cmp  %rax, %r9                  # guard BEFORE first vector iteration
    jae  .Lscalar                   # nothing to vectorize -> scalar only

.Lvec:
    # ymm0 = A[i][j..j+3]
    vmovupd (%r10,%r9,8), %ymm0
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0     # + left neighbour
    vaddpd   8(%r10,%r9,8), %ymm0, %ymm0     # + right neighbour
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0       # + up neighbour
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0       # + down neighbour
    vmulpd  %ymm15, %ymm0, %ymm0             # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)
    add  $4, %r9
    cmp  %rax, %r9
    jb   .Lvec

.Lscalar:
    # Scalar remainder: columns j .. n-2
    lea  -1(%rsi), %rax             # n - 1
    cmp  %rax, %r9
    jae  .Lrow_advance              # nothing left in this row
.Lscalar_loop:
    # xmm0 = A[i][j]
    vmovsd (%r10,%r9,8), %xmm0
    vaddsd -8(%r10,%r9,8), %xmm0, %xmm0      # + left neighbour
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0      # + right neighbour
    vaddsd (%rbx,%r9,8), %xmm0, %xmm0        # + up neighbour
    vaddsd (%r12,%r9,8), %xmm0, %xmm0        # + down neighbour
    vmulsd %xmm15, %xmm0, %xmm0              # * 0.2
    vmovsd %xmm0, (%r11,%r9,8)
    inc  %r9
    cmp  %rax, %r9                          # j < n - 1
    jb   .Lscalar_loop

.Lrow_advance:
    add  %r13, %r10
    add  %r13, %rbx
    add  %r13, %r12
    add  %r13, %r11
    inc  %r8
    cmp  %rax, %r8                          # i < n - 1
    jb   .Lrow

    # Swap source and destination for the next half-step.
    xchg %rdx, %rcx
    dec  %rdi
    jne  .Lhalf_step

    pop  %r13
    pop  %r12
    pop  %rbx
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lone_fifth:
    .double 0.2
