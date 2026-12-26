# jacobi2d - 2D Jacobi stencil iteration
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Repeats tsteps times:
#   B interior = 0.2 * (A center + left + right + up + down)
#   A interior = 0.2 * (B center + left + right + up + down)
# Borders of both A and B are left unchanged.
#
# Implementation: each timestep consists of two passes. Each pass
# computes the full interior of one array from the other using AVX
# (4 doubles per iteration), with a scalar tail for the leftover
# columns. After each pass the source/destination roles are swapped,
# so pass 1 writes B from A and pass 2 writes A from B.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .section .rodata
    .align 32
const_02:
    .double 0.2

    .text
jacobi2d:
    # Args: rdi = tsteps, rsi = n, rdx = A, rcx = B
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r15              # r15 = n
    mov     %rsi, %r14
    shl     $3, %r14                # r14 = n * 8 (row stride in bytes)
    lea     -5(%r15), %rdi          # rdi = n - 5 (last j allowed for vector loop)
    lea     -2(%r15), %rbx          # rbx = n - 2 (last interior column index)
    mov     %rdi, %r12              # r12 = tsteps counter

    vmovddup const_02(%rip), %ymm8     # ymm8 = 0.2 broadcast to 4 lanes
    vmovsd   const_02(%rip), %xmm9    # xmm9 = 0.2 for scalar tail

    mov     %rdx, %r8               # r8 = src base = A
    mov     %rcx, %r9               # r9 = dst base = B

time_loop:
    # ------- one pass: dst interior <- avg of src neighbors -------
    mov     %r8, %r10
    add     %r14, %r10              # r10 = &src[1][0] (first interior row)
    mov     %r9, %r11
    add     %r14, %r11              # r11 = &dst[1][0]
    mov     %r15, %rbp
    sub     $2, %rbp                # rbp = n - 2 interior rows

row_loop:
    lea     (%r10,%r14), %rax       # rax = &src[i+1][0] (down row)
    lea     -8(%r10)                # (no-op placeholder, removed below)
    lea     (%r10,%r14,1), %rdx     # scratch (overwritten immediately)
    lea     -1(%rdx)                # scratch
    lea     -8(%rax,%r14), %r13     # r13 = &src[i-1][0] (up row) = src[i][0]+r14-r14-8... see below

    .macro passing
    .endm
    # (recompute up row properly)
    mov     %r10, %r13
    sub     %r14, %r13              # r13 = &src[i-1][0]

    mov     $1, %rdx                # j = 1

vec_loop:
    cmp     %rdi, %rdx
    jg      vec_done                # while j <= n-5
    vmovupd (%r13,%rdx,8), %ymm0    # up[j..j+3]
    vmovupd (%r10,%rdx,8), %ymm1    # center[j..j+3]
    vmovupd (%rax,%rdx,8), %ymm2    # down[j..j+3]
    vmovupd -8(%r10,%rdx,8), %ymm3  # center[j-1..j+2]
    vmovupd 8(%r10,%rdx,8), %ymm4   # center[j+1..j+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdx,8)
    add     $4, %rdx
    jmp     vec_loop
vec_done:
    cmp     %rbx, %rdx
    jg      scalar_done             # if j > n-2, nothing left
scalar_loop:
    vmovsd  (%r13,%rdx,8), %xmm0    # up[j]
    vmovsd  (%rax,%rdx,8), %xmm1    # down[j]
    vmovsd  (%r10,%rdx,8), %xmm2    # center[j]
    vmovsd  -8(%r10,%rdx,8), %xmm3  # left[j-1]
    vmovsd  8(%r10,%rdx,8), %xmm4   # right[j+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rdx,8)
    inc     %rdx
    cmp     %rbx, %rdx
    jle     scalar_loop
scalar_done:
    add     %r14, %r10              # next src row
    add     %r14, %r11              # next dst row
    sub     $1, %rbp
    jne     row_loop

    # ------- swap src and dst (B <- A, then A <- B per timestep) -------
    mov     %r8, %rax
    mov     %r9, %r8
    mov     %rax, %r9

    sub     $1, %r12
    jne     time_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d

# Local variables of the pass:
#   r8  : src base (A or B, alternates)
#   r9  : dst base (B or A, alternates)
#   r10 : &src[i][0]   r11 : &dst[i][0]
#   rax : &src[i+1][0] r13 : &src[i-1][0]
#   rdx : j (column index, in elements)
#   r12 : tsteps counter
#   rbx : n-2 (last interior column)   rdi : n-5 (vec loop bound)
#   rbp : row counter   r14 : n*8   r15 : n
