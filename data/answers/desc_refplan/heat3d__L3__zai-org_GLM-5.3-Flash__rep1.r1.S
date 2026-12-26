# void heat3d(long tsteps, long n, double *A, double *B)
#
# 7-point stencil, two half-steps per time step (A->B, then B->A).
# Interior points only: 1 <= i,j,k <= n-2.  Boundary fixed in both arrays.
#
# Registers (System V): rdi = tsteps, rsi = n, rdx = A, rcx = B.
# rdi becomes 2*tsteps half-steps; rdx/rcx are the source/destination
# base pointers and are swapped after every half-step.
#
# Per-line pointers (recomputed at each half-step start, marched after):
#   rax = source center line (i,j,0)      r8  = destination center line
#   r11 = line (i-1,j)                    rbp = line (i+1,j)
#   r12 = line (i,j-1)                    r13 = line (i,j+1)
# r14 = 8n (line stride), r10 = byte offset of k inside a line,
# r15 = rows remaining, rsi = columns remaining in the current row.
# Loop bounds that change with n live in stack slots:
#   (%rsp)     = 8 + 32*floor((n-2)/4)   (byte end of 4-wide vector part)
#   8(%rsp)    = 8*(n-1)                 (byte end of scalar tail)
#   16(%rsp)   = n-2
# ymm15 = 0.125 in all four lanes; ymm0-ymm5 are temporaries.

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp

    mov  %rsi, %r14
    shl  $3, %r14                # r14 = 8n

    lea  -2(%rsi), %rax
    mov  %rax, 16(%rsp)          # n - 2

    lea  -2(%rsi), %rax
    shr  $2, %rax                # floor((n-2)/4) vector quad-groups
    shl  $5, %rax
    add  $8, %rax
    mov  %rax, (%rsp)            # byte end of vector part

    lea  -8(%r14), %rax
    mov  %rax, 8(%rsp)           # 8*(n-1): byte end of scalar part

    add  %rdi, %rdi              # 2 * tsteps half-steps

    vmovapd .LC125(%rip), %ymm15 # 0.125 in all lanes (full 32-byte object)

.Lhalf:
    # ---- build the six line pointers for this half-step ----
    mov  16(%rsp), %rax          # n-2
    add  $2, %rax                # n
    imul %r14, %rax              # 8*n*n
    mov  %rax, %rsi              # plane stride P = 8n^2

    lea  (%rdx,%rsi), %rax       # + 8n below: source line (1,1)
    add  %r14, %rax
    lea  (%rcx,%rsi), %r8        # destination line (1,1)
    add  %r14, %r8
    lea  (%rdx,%r14), %r11       # source line (0,1)
    lea  (%rdx,%rsi,2), %rbp     # source line (2,1)
    add  %r14, %rbp
    lea  (%rdx,%rsi), %r12       # source line (1,0)
    lea  (%rdx,%rsi), %r13       # source line (1,2)
    add  %r14, %r13
    add  %r14, %r13

    mov  16(%rsp), %r15          # rows remaining = n-2
.Lrow:
    mov  16(%rsp), %rsi          # lines remaining = n-2
.Lline:
    mov  $8, %r10                # byte offset of k = 1
    jmp  .Lvcheck
.Lvloop:
    vmovupd (%rax,%r10), %ymm4            # c
    vaddpd  %ymm4, %ymm4, %ymm5           # 2c
    vmovupd (%rbp,%r10), %ymm0
    vsubpd  %ymm5, %ymm0, %ymm0
    vaddpd  (%r11,%r10), %ymm0, %ymm0     # d along i
    vmovupd (%r13,%r10), %ymm1
    vsubpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%r12,%r10), %ymm1, %ymm1     # d along j
    vmovupd 8(%rax,%r10), %ymm2
    vsubpd  %ymm5, %ymm2, %ymm2
    vaddpd  -8(%rax,%r10), %ymm2, %ymm2   # d along k
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3          # 0.125 * (d_i + d_j + d_k)
    vaddpd  %ymm4, %ymm3, %ymm3           # + c
    vmovupd %ymm3, (%r8,%r10)
    add  $32, %r10
.Lvcheck:
    cmp  (%rsp), %r10
    jb   .Lvloop

.Lsloop:                                  # scalar tail, one k at a time
    vmovsd  (%rax,%r10), %xmm4            # c
    vaddsd  %xmm4, %xmm4, %xmm5           # 2c
    vmovsd  (%rbp,%r10), %xmm0
    vsubsd  %xmm5, %xmm0, %xmm0
    vaddsd  (%r11,%r10), %xmm0, %xmm0     # d along i
    vmovsd  (%r13,%r10), %xmm1
    vsubsd  %xmm5, %xmm1, %xmm1
    vaddsd  (%r12,%r10), %xmm1, %xmm1     # d along j
    vmovsd  8(%rax,%r10), %xmm2
    vsubsd  %xmm5, %xmm2, %xmm2
    vaddsd  -8(%rax,%r10), %xmm2, %xmm2   # d along k
    vaddsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3          # 0.125 * (d_i + d_j + d_k)
    vaddsd  %xmm4, %xmm3, %xmm3           # + c
    vmovsd  %xmm3, (%r8,%r10)
    add  $8, %r10
.Lscheck:
    cmp  8(%rsp), %r10
    jb   .Lsloop

    # ---- advance all six line pointers by one line (8n bytes) ----
    add  %r14, %rax
    add  %r14, %r8
    add  %r14, %r11
    add  %r14, %rbp
    add  %r14, %r12
    add  %r14, %r13
    dec  %rsi
    jnz  .Lline

    # ---- end of row: j wraps n-1 -> 1 and i -> i+1: advance 16n more ----
    lea  (%rax,%r14,2), %rax
    lea  (%r8,%r14,2), %r8
    lea  (%r11,%r14,2), %r11
    lea  (%rbp,%r14,2), %rbp
    lea  (%r12,%r14,2), %r12
    lea  (%r13,%r14,2), %r13
    dec  %r15
    jnz  .Lrow

    xchg %rdx, %rcx              # swap source and destination
    dec  %rdi
    jnz  .Lhalf

    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    vzeroupper
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.LC125:
    .double 0.125, 0.125, 0.125, 0.125
