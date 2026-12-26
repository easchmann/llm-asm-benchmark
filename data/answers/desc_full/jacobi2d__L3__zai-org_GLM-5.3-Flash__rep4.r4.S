# jacobi2d - 2D Jacobi stencil iteration
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Repeats tsteps times:
#   B interior = 0.2 * (A center + up + down + left + right)
#   A interior = 0.2 * (B center + up + down + left + right)
# Borders of both A and B are left unchanged.
#
# Each timestep consists of TWO passes; each pass computes the full
# interior of one array from the other using AVX (4 doubles per
# iteration) with a scalar tail, then the src/dst roles are swapped.
#
# NOTE: the 0.2 constant is stored as FOUR consecutive doubles so the
# 32-byte memory read performed by "vmovddup const, %ymm" is fully
# defined; broadcasting then puts 0.2 in every lane of %ymm8.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .section .rodata
    .align 32
const_02:
    .double 0.2, 0.2, 0.2, 0.2      # 32 bytes: vmovddup reads all of it

    .text
jacobi2d:
    # Args on entry: rdi = tsteps, rsi = n, rdx = A, rcx = B
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = tsteps counter
    mov     %rdx, %r8               # r8 = src base = A
    mov     %rcx, %r9               # r9 = dst base = B
    mov     %rsi, %r14
    shl     $3, %r14                # r14 = n * 8 (row stride in bytes)
    lea     -5(%rsi), %rdi          # rdi = n - 5 (last allowed j for vector loop)
    lea     -2(%rsi), %rbx          # rbx = n - 2 (last interior column index)

    vmovddup const_02(%rip), %ymm8  # ymm8 = broadcast of q0,q2 = 0.2 in all 4 lanes
    vmovsd  const_02(%rip), %xmm9   # xmm9 = 0.2 for scalar tail (8-byte load)

time_loop:
    mov     $2, %rcx                # two passes per timestep
pass_loop:
    mov     %r8, %r10
    add     %r14, %r10              # r10 = &src[1][0] (first interior row)
    mov     %r9, %r11
    add     %r14, %r11              # r11 = &dst[1][0]
    mov     %rsi, %rbp
    sub     $2, %rbp                # rbp = n - 2 interior rows

row_loop:
    lea     (%r10,%r14), %rax       # rax = &src[i+1][0] (down row)
    mov     %r10, %r13
    sub     %r14, %r13              # r13 = &src[i-1][0] (up row)
    mov     $1, %rdx                # j = 1

vec_loop:
    cmp     %rdi, %rdx
    jg      vec_done                # while j <= n-5
    vmovupd (%r10,%rdx,8), %ymm0    # center[j..j+3]
    vmovupd (%r13,%rdx,8), %ymm1    # up[j..j+3]
    vmovupd (%rax,%rdx,8), %ymm2    # down[j..j+3]
    vmovupd -8(%r10,%rdx,8), %ymm3  # center[j-1..j+2] (left neighbors)
    vmovupd 8(%r10,%rdx,8), %ymm4   # center[j+1..j+4] (right neighbors)
    vaddpd  %ymm1, %ymm0, %ymm0     # center + up
    vaddpd  %ymm2, %ymm0, %ymm0     # + down
    vaddpd  %ymm3, %ymm0, %ymm0     # + left
    vaddpd  %ymm4, %ymm0, %ymm0     # + right
    vmulpd  %ymm8, %ymm0, %ymm0     # * 0.2
    vmovupd %ymm0, (%r11,%rdx,8)
    add     $4, %rdx
    jmp     vec_loop
vec_done:
    cmp     %rbx, %rdx
    jg      scalar_done             # if j > n-2, nothing left
scalar_loop:
    vmovsd  (%r10,%rdx,8), %xmm2    # center[j]
    vmovsd  (%r13,%rdx,8), %xmm1    # up[j]
    vmovsd  (%rax,%rdx,8), %xmm3    # down[j]
    vmovsd  -8(%r10,%rdx,8), %xmm4  # left[j-1]
    vmovsd  8(%r10,%rdx,8), %xmm5   # right[j+1]
    vaddsd  %xmm1, %xmm2, %xmm2     # center + up
    vaddsd  %xmm3, %xmm2, %xmm2     # + down
    vaddsd  %xmm4, %xmm2, %xmm2     # + left
    vaddsd  %xmm5, %xmm2, %xmm2     # + right
    vmulsd  %xmm9, %xmm2, %xmm2     # * 0.2
    vmovsd  %xmm2, (%r11,%rdx,8)
    inc     %rdx
    cmp     %rbx, %rdx
    jle     scalar_loop
scalar_done:
    add     %r14, %r10              # next src row
    add     %r14, %r11              # next dst row
    sub     $1, %rbp
    jne     row_loop

    # ------- swap src and dst (pass1: B<-A, pass2: A<-B) -------
    mov     %r8, %rax
    mov     %r9, %r8
    mov     %rax, %r9

    sub     $1, %rcx
    jne     pass_loop               # do the second pass of this timestep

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

# Register usage:
#   r8  : src base (A or B, alternates per pass)
#   r9  : dst base (B or A, alternates per pass)
#   r10 : &src[i][0]   r11 : &dst[i][0]
#   rax : &src[i+1][0] r13 : &src[i-1][0]
#   rdx : j (column index, in elements)
#   r12 : tsteps counter
#   rcx : pass counter (2 per timestep)
#   rbx : n-2 (last interior column)   rdi : n-5 (vec loop bound)
#   rbp : row counter   r14 : n*8   rsi : n (preserved across timesteps)
