# heat3d: 7-point stencil heat equation solver on 3D scalars.
# void heat3d(long tsteps, long n, double *A, double *B)
# A/B are n*n*n, index (i,j,k) -> (i*n + j)*n + k. Boundaries fixed.
# Each time step: B = A + 0.125*(second differences of A), then A = (same from B).

    .text
    .globl heat3d
    .type  heat3d, @function

# Register allocation across the whole function:
#   r12 = tsteps, r13 = n, r14 = n*n, rbx = B, r15 = A, ymm6 = 0.125
# Inside .Lupdate:
#   rax = center ptr, rcx = center - n2, rdx = center + n2,
#   r8  = center - n,  r9  = center + n,  r11 = dst ptr,
#   rsi/rdi/rbp/r10 = loop counters / scratch

heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    mov  %rdi, %r12              # tsteps
    mov  %rsi, %r13              # n
    mov  %rdx, %r15              # A
    mov  %rcx, %rbx              # B
    mov  %r13, %r14
    imul %r13, %r14              # n2 = n*n

    vbroadcastsd .LC125(%rip), %ymm6   # ymm6/xmm6 = 0.125

.Ltime_loop:
    mov  %r15, %rsi              # src = A
    mov  %rbx, %rdi              # dst = B
    call .Lupdate
    mov  %rbx, %rsi              # src = B
    mov  %r15, %rdi              # dst = A
    call .Lupdate
    dec  %r12
    jnz  .Ltime_loop

    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

# ------------------------------------------------------------------
# .Lupdate: internal stencil pass (never exported).
# Inputs:  rdi = dst array, rsi = src array (both n^3 doubles).
# For every interior point:
#   dst[i,j,k] = src[i,j,k]
#     + 0.125 * ( (src[i-1,j,k] - 2*src + src[i+1,j,k])
#               + (src[i,j-1,k] - 2*src + src[i,j+1,k])
#               + (src[i,j,k-1] - 2*src + src[i,j,k+1]) )
# ------------------------------------------------------------------
.Lupdate:
    # Pointers start at (i=1, j=1, k=1): byte offset n2 + n + 1
    mov  %rsi, %rax
    add  %r14, %rax
    add  %r13, %rax
    inc  %rax                    # pc  = center
    mov  %rax, %rcx
    sub  %r14, %rcx              # pmi = pc - n2   (i-1)
    mov  %rax, %rdx
    add  %r14, %rdx              # ppi = pc + n2   (i+1)
    mov  %rax, %r8
    sub  %r13, %r8               # pmj = pc - n    (j-1)
    mov  %rax, %r9
    add  %r13, %r9               # ppj = pc + n    (j+1)
    mov  %rdi, %r11
    add  %r14, %r11
    add  %r13, %r11
    inc  %r11                    # pd  = dst center

    mov  %r13, %rbp
    sub  $2, %rbp                # i loop count = n-2
.Li_loop:
    mov  %r13, %rdi
    sub  $2, %rdi                # j loop count = n-2
.Lj_loop:
    lea  -2(%r13), %rsi          # k interior count = n-2
    mov  %rsi, %r10
    shr  $2, %rsi                # vector (4-wide) iteration count
    and  $3, %r10                # scalar remainder count
    test %rsi, %rsi
    jz   .Lscalar_only

.Lkvec:                          # ---- AVX: 4 k-values per iteration ----
    vmovupd (%rax), %ymm2        # c
    vaddpd  %ymm2, %ymm2, %ymm5  # 2c
    vmovupd (%rcx), %ymm0        # i-1 neighbours
    vaddpd  (%rdx), %ymm0, %ymm0
    vsubpd  %ymm5, %ymm0, %ymm0  # d_i = (i-1)+(i+1) - 2c
    vmovupd (%r8), %ymm3         # j-1 neighbours
    vaddpd  (%r9), %ymm3, %ymm3
    vsubpd  %ymm5, %ymm3, %ymm3  # d_j
    vmovupd -1(%rax), %ymm4      # k-1 neighbours
    vaddpd  1(%rax), %ymm4, %ymm4
    vsubpd  %ymm5, %ymm4, %ymm4  # d_k
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0  # d_i + d_j + d_k
    vmulpd  %ymm6, %ymm0, %ymm0  # * 0.125
    vaddpd  %ymm2, %ymm0, %ymm0  # + c
    vmovupd %ymm0, (%r11)
    add  $4, %rax
    add  $4, %rcx
    add  $4, %rdx
    add  $4, %r8
    add  $4, %r9
    add  $4, %r11
    dec  %rsi
    jnz  .Lkvec

.Lscalar_only:                   # ---- scalar remainder (0..3 points) ----
    mov  %r10, %rsi
    test %rsi, %rsi
    jz   .Lkend
.Lkscl:
    vmovsd (%rax), %xmm2         # c
    vaddsd %xmm2, %xmm2, %xmm5   # 2c
    vmovsd (%rcx), %xmm0
    vaddsd (%rdx), %xmm0, %xmm0
    vsubsd %xmm5, %xmm0, %xmm0   # d_i
    vmovsd (%r8), %xmm3
    vaddsd (%r9), %xmm3, %xmm3
    vsubsd %xmm5, %xmm3, %xmm3   # d_j
    vmovsd -1(%rax), %xmm4
    vaddsd 1(%rax), %xmm4, %xmm4
    vsubsd %xmm5, %xmm4, %xmm4   # d_k
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0   # c + 0.125*(d_i+d_j+d_k)
    vmovsd %xmm0, (%r11)
    inc  %rax
    inc  %rcx
    inc  %rdx
    inc  %r8
    inc  %r9
    inc  %r11
    dec  %rsi
    jnz  .Lkscl

.Lkend:                          # advance from (j,k=n-1) to (j+1,k=1): +2
    add  $2, %rax
    add  $2, %rcx
    add  $2, %rdx
    add  $2, %r8
    add  $2, %r9
    add  $2, %r11
    dec  %rdi
    jnz  .Lj_loop

    lea  2(%r13,%r13,1), %r10    # advance from (i,j=n-1,k=n-1) to (i+1,j=1,k=1): 2n+2
    add  %r10, %rax
    add  %r10, %rcx
    add  %r10, %rdx
    add  %r10, %r8
    add  %r10, %r9
    add  %r10, %r11
    mov  %r13, %rdi
    sub  $2, %rdi
    dec  %rbp
    jnz  .Li_loop
    ret

    .section .rodata
    .align 8
.LC125:
    .double 0.125
