# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
# 3-D 7-point heat stencil, x86-64 System V, GNU as (AT&T syntax), Linux.
# Uses AVX (256-bit).  No AVX-512, no external calls.
#
# Layout: element (i,j,k) of an n x n x n array is at index (i*n + j)*n + k.
# Per time step:  B <- stencil(A), then A <- stencil(B).
# Only interior elements (1 <= i,j,k <= n-2) are written.
#
# Register conventions across the whole file:
#   %rbx = tsteps   %rbp = n   %r15 = n*n   %r12 = A   %r13 = B
# ---------------------------------------------------------------------------
    .text
    .p2align 4
    .globl heat3d
    .type  heat3d, @function
heat3d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                       # keep %rsp 16-byte aligned

    mov  %rsi, %rbp                     # %rbp = n
    mov  %rdi, %rbx                     # %rbx = tsteps
    mov  %rdx, %r12                     # %r12 = A
    mov  %rcx, %r13                     # %r13 = B
    mov  %rsi, %rax
    imul %rsi, %rax                     # %rax = n*n
    mov  %rax, %r15                     # %r15 = n*n

.Ltime_loop:
    mov  %r12, %rdi
    mov  %r13, %rsi
    call .Lkernel                       # B <- stencil(A)
    mov  %r13, %rdi
    mov  %r12, %rsi
    call .Lkernel                       # A <- stencil(B)
    dec  %rbx
    jnz  .Ltime_loop

    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size heat3d, .-heat3d

# ---------------------------------------------------------------------------
# Internal kernel:  dst(i,j,k) = src(i,j,k)
#                  + 0.125*(src(i+1,j,k) - 2*src(i,j,k) + src(i-1,j,k))
#                  + 0.125*(src(i,j+1,k) - 2*src(i,j,k) + src(i,j-1,k))
#                  + 0.125*(src(i,j,k+1) - 2*src(i,j,k) + src(i,j,k-1))
# for 1 <= i,j,k <= n-2.
#
# Numerically: result = 0.125 * ( sum of the 6 neighbours + 2*center ).
#
# in : %rdi = src, %rsi = dst, %rbp = n, %r15 = n*n
# clobbers : %rax %rcx %rdx %rdi %rsi %r8-%r11  and all xmm/ymm
# preserves: %rbx %rbp %r12 %r13 %r14 %r15
# ---------------------------------------------------------------------------
    .p2align 4
.Lkernel:
    push %r14

    # broadcast constant 0.125 into all lanes of %ymm15 (AVX only)
    vmovsd    .LC125(%rip), %xmm0
    vmovddup  %xmm0, %xmm0
    vmovaps   %xmm0, %xmm15
    vinsertf128 $1, %xmm0, %ymm15, %ymm15

    # %r8 = &src[ (1*n + 1) ] and %r9 = &dst[ (1*n + 1) ]
    # (base of the centre row for i = 1, j = 1)
    mov  %r15, %rax
    add  %rbp, %rax                     # n*n + n  (element units)
    shl  $3, %rax                       # -> bytes
    lea  (%rdi, %rax), %r8              # %r8 = src centre row base
    lea  (%rsi, %rax), %r9              # %r9 = dst centre row base

    mov  %rbp, %rax
    shl  $3, %rax                       # 8n bytes = one j row
    mov  %rax, %r10
    neg  %r10                           # %r10 = -8n     (j-1 row offset)
    mov  %rax, %r11                     # %r11 = +8n     (j+1 row / row stride)
    mov  %r15, %rsi
    shl  $3, %rsi
    neg  %rsi                           # %rsi = -8*n*n  (i-1 plane offset)
    mov  %r15, %rdi
    shl  $3, %rdi                       # %rdi = +8*n*n  (i+1 plane offset)

    mov  %rbp, %rdx
    sub  $2, %rdx                       # %rdx = i-iteration count (n-2)

.Li_loop:
    mov  %rdx, %rcx                     # %rcx = j-iteration count (n-2)

    .p2align 4
.Lj_loop:
    movq $8, %r14                       # %r14 = byte offset of k = 1 in row

    mov  %rbp, %rax
    sub  $2, %rax
    shr  $2, %rax                       # number of 4-wide vector groups = (n-2)/4
    test %rax, %rax
    jz   .Lscalar

    .p2align 4
.Lv_loop:
    vmovupd -8(%r8,%r14), %ymm0         # A[i][j][k-1 .. k+2]
    vmovupd  8(%r8,%r14), %ymm1         # A[i][j][k+1 .. k+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd (%r8,%r10), %ymm0, %ymm0     # + A[i][j-1][k .. k+3]
    vaddpd (%r8,%r11), %ymm0, %ymm0     # + A[i][j+1][k .. k+3]
    vaddpd (%r8,%rsi), %ymm0, %ymm0     # + A[i-1][j][k .. k+3]
    vaddpd (%r8,%rdi), %ymm0, %ymm0     # + A[i+1][j][k .. k+3]
    vaddpd (%r8,%r14), %ymm0, %ymm0     # + A[i][j][k .. k+3]
    vaddpd (%r8,%r14), %ymm0, %ymm0     # + A[i][j][k .. k+3]  (again)
    vmulpd %ymm15, %ymm0, %ymm0         # * 0.125
    vmovupd %ymm0, (%r9,%r14)
    add  $32, %r14
    dec  %rax
    jnz  .Lv_loop

.Lscalar:
    mov  %rbp, %rax
    sub  $2, %rax
    and  $3, %rax                       # remaining 0..3 tail elements
    jz   .Lnext_j

.Ls_loop:
    vmovsd -8(%r8,%r14), %xmm0
    vmovsd  8(%r8,%r14), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd (%r8,%r10), %xmm0, %xmm0
    vaddsd (%r8,%r11), %xmm0, %xmm0
    vaddsd (%r8,%rsi), %xmm0, %xmm0
    vaddsd (%r8,%rdi), %xmm0, %xmm0
    vaddsd (%r8,%r14), %xmm0, %xmm0
    vaddsd (%r8,%r14), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r14)
    add  $8, %r14
    dec  %rax
    jnz  .Ls_loop

.Lnext_j:
    add  %r11, %r8                      # advance both row bases by one row
    add  %r11, %r9
    dec  %rcx
    jnz  .Lj_loop

    add  %r11, %r8                      # skip from row (i, n-1) to row (i+1, 1)
    add  %r11, %r8                      #   (one boundary row each side)
    add  %r11, %r9
    add  %r11, %r9
    dec  %rdx
    jnz  .Li_loop

    pop  %r14
    ret

    .section .rodata
    .p2align 3
.LC125:
    .quad 0x3FC0000000000000            # 0.125
