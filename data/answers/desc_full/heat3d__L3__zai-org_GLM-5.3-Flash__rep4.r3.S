# heat3d: 7-point stencil heat equation solver on 3D scalars.
# void heat3d(long tsteps, long n, double *A, double *B)
# A/B are n*n*n, index (i,j,k) -> (i*n + j)*n + k. Boundaries fixed.
# Each time step: B = A + 0.125*(second differences of A), then A = (same from B).
# All pointer arithmetic here is in BYTE strides: element stride 8,
# row stride 8n, plane stride 8n*n, vector(4 doubles) stride 32.

    .text
    .globl heat3d
    .type  heat3d, @function

# Register allocation:
#   r12 = tsteps, r13 = n, r14 = 8*n*n (plane byte stride),
#   rbx = B, r15 = A, ymm6/xmm6 = 0.125
# Inside .Lupdate:
#   rax = pc  (center), rcx = pmi (center - 8n^2), rdx = ppi (center + 8n^2),
#   r8  = pmj (center - 8n),      r9  = ppj (center + 8n),
#   r11 = pd  (dst center), r10/rsi = loop counters/scratch, rbp = i count,
#   rdi = j count, ymm2..ymm5 = scratch

heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp                # keeps rsp 16-byte aligned
    vmovupd %xmm6, (%rsp)         # save callee-saved xmm6 (upper half need not be saved)

    mov  %rdi, %r12               # tsteps
    mov  %rsi, %r13               # n
    mov  %rdx, %r15               # A
    mov  %rcx, %rbx               # B
    mov  %r13, %r14
    imul %r14, %r14
    shl  $3, %r14                 # r14 = 8*n*n (plane byte stride)

    vmovsd .LC125(%rip), %xmm6
    vbroadcastsd %xmm6, %ymm6     # ymm6 = 0.125 in all lanes

.Ltime_loop:
    mov  %r15, %rsi               # src = A
    mov  %rbx, %rdi               # dst = B
    call .Lupdate
    mov  %rbx, %rsi               # src = B
    mov  %r15, %rdi               # dst = A
    call .Lupdate
    dec  %r12
    jnz  .Ltime_loop

    vzeroupper
    vmovupd (%rsp), %xmm6
    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size heat3d, .-heat3d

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
    mov  %r13, %r10
    shl  $3, %r10                 # r10 = 8*n (row byte stride)
    lea  (%r14,%r10), %rax
    add  %rsi, %rax               # src + 8n^2 + 8n  -> element (i=1,j=1,k=0)
    add  $8, %rax                 # pc  = src + 8n^2 + 8n + 8  -> (i=1,j=1,k=1)
    lea  8(%r14,%r10), %rsi
    add  %rdi, %rsi               # dst + 8n^2 + 8n + 8 -> dst element (1,1,1)
    mov  %rsi, %r11               # pd  = dst + 8n^2 + 8n + 8  (same offset as pc)
    mov  %rax, %rcx
    sub  %r14, %rcx               # pmi = pc - 8n^2            (i-1)
    mov  %rax, %rdx
    add  %r14, %rdx               # ppi = pc + 8n^2            (i+1)
    mov  %rax, %r8
    sub  %r10, %r8                # pmj = pc - 8n              (j-1)
    mov  %rax, %r9
    add  %r10, %r9                # ppj = pc + 8n              (j+1)
    lea  -2(%r13), %rbp           # i loop count = n-2

.Li_loop:
    lea  -2(%r13), %rdi           # j loop count = n-2
.Lj_loop:
    lea  -2(%r13), %rsi           # k interior count = n-2
    mov  %rsi, %r10
    shr  $2, %rsi                 # vector (4-wide) iteration count
    and  $3, %r10                 # scalar remainder count
    test %rsi, %rsi
    jz   .Lscalar_only

.Lkvec:                           # ---- AVX: 4 k-values per iteration ----
    vmovupd (%rax), %ymm2         # c
    vaddpd  %ymm2, %ymm2, %ymm5   # 2c
    vmovupd (%rcx), %ymm0         # i-1 neighbours
    vaddpd  (%rdx), %ymm0, %ymm0
    vsubpd  %ymm5, %ymm0, %ymm0   # d_i = (i-1)+(i+1) - 2c
    vmovupd (%r8), %ymm3          # j-1 neighbours
    vaddpd  (%r9), %ymm3, %ymm3
    vsubpd  %ymm5, %ymm3, %ymm3   # d_j
    vmovupd -8(%rax), %ymm4       # k-1 neighbours
    vaddpd  8(%rax), %ymm4, %ymm4
    vsubpd  %ymm5, %ymm4, %ymm4   # d_k
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0   # d_i + d_j + d_k
    vmulpd  %ymm6, %ymm0, %ymm0   # * 0.125
    vaddpd  %ymm2, %ymm0, %ymm0   # + c
    vmovupd %ymm0, (%r11)
    add  $32, %rax
    add  $32, %rcx
    add  $32, %rdx
    add  $32, %r8
    add  $32, %r9
    add  $32, %r11
    dec  %rsi
    jnz  .Lkvec

.Lscalar_only:                    # ---- scalar remainder (0..3 points) ----
    test %r10, %r10
    jz   .Lkend
.Lkscl:
    vmovsd (%rax), %xmm2          # c
    vaddsd %xmm2, %xmm2, %xmm5    # 2c
    vmovsd (%rcx), %xmm0
    vaddsd (%rdx), %xmm0, %xmm0
    vsubsd %xmm5, %xmm0, %xmm0    # d_i
    vmovsd (%r8), %xmm3
    vaddsd (%r9), %xmm3, %xmm3
    vsubsd %xmm5, %xmm3, %xmm3    # d_j
    vmovsd -8(%rax), %xmm4
    vaddsd 8(%rax), %xmm4, %xmm4
    vsubsd %xmm5, %xmm4, %xmm4    # d_k
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0    # c + 0.125*(d_i+d_j+d_k)
    vmovsd %xmm0, (%r11)
    add  $8, %rax
    add  $8, %rcx
    add  $8, %rdx
    add  $8, %r8
    add  $8, %r9
    add  $8, %r11
    dec  %r10
    jnz  .Lkscl

.Lkend:                           # pointer is at k = n-1; jump to (j+1, k=1): +2 elements
    add  $16, %rax
    add  $16, %rcx
    add  $16, %rdx
    add  $16, %r8
    add  $16, %r9
    add  $16, %r11
    dec  %rdi
    jnz  .Lj_loop
    # after final j iteration pointer is at (i, n-1, 1);
    # jump to (i+1, 1, 1): +2n elements = 16n bytes
    mov  %r13, %rsi
    shl  $4, %rsi
    add  %rsi, %rax
    add  %rsi, %rcx
    add  %rsi, %rdx
    add  %rsi, %r8
    add  %rsi, %r9
    add  %rsi, %r11
    dec  %rbp
    jnz  .Li_loop
    ret

    .section .rodata
    .align 8
.LC125:
    .double 0.125
