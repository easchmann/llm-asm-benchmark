# heat3d(long tsteps, long n, double *A, double *B)
#
# Performs tsteps steps of an explicit 3-D heat equation stencil over the
# interior points 1 <= i,j,k <= n-2.  Each step consists of two half-steps:
#   B = A + 0.125*(D_i A + D_j A + D_k A)
#   A = B + 0.125*(D_i B + D_j B + D_k B)
# Boundaries of both arrays are never written.
#
# Implementation: vectorized over the fastest index k with AVX (4 doubles
# per iteration, unaligned loads/stores), with a scalar tail loop.
# The half-step code is executed 2*tsteps times with the src/dst base
# pointers swapped each time; after an even number of halves both A and B
# hold consistently updated data.
#
# Register allocation:
#   r15 = remaining half-steps, r13 = n, r14 = n*n,
#   rbx = src base, r12 = dst base (swapped between half-steps)
#   rbp = i counter, r8  = j counter, r9  = elements covered by full vectors
#   r10 = src row (element k=1), r11 = dst row (element k=1)
#   rax,rdx,rsi,rdi = i/j neighbor row pointers
#   rcx = k index, ymm15 = 0.125

    .section .rodata
    .align 32
.LC0:
    .quad 0x3fe0000000000000            # 0.125

    .text
    .globl heat3d
    .type  heat3d, @function
    .p2align 4
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15                  # tsteps
    mov     %rsi, %r13                  # n
    mov     %rdx, %rbx                  # A  (source of first half-step)
    mov     %rcx, %r12                  # B  (destination of first half-step)
    mov     %rsi, %r14
    imul    %rsi, %r14                  # n*n
    add     %r15, %r15                  # 2 * tsteps half-steps
    vbroadcastsd .LC0(%rip), %ymm15     # 0.125 broadcast

.Lhalf:
    # Row pointer for plane i=1, row j=1, element k=1:
    #   offset = (1*n + 1)*n + 1 = n2 + n + 1
    lea     1(%rbx,%r14), %r10
    lea     1(%r12,%r14), %r11
    add     %r13, %r10
    add     %r13, %r11
    lea     -2(%r13), %r9               # elements handled by full vectors:
    and     $-4, %r9                    #   (n-2) & ~3
    lea     -2(%r13), %rbp              # i counter: n-2 planes
.Li:
    lea     -2(%r13), %r8               # j counter: n-2 rows
.Lj:
    # Neighbor rows, each pointing at element k=1
    lea     (%r10,%r13), %rdx           # row (i, j+1)
    mov     %r10, %rsi
    sub     %r13, %rsi                  # row (i, j-1)
    lea     (%r10,%r14), %rdi           # row (i+1, j)
    mov     %r10, %rax
    sub     %r14, %rax                  # row (i-1, j)

    # ---- vector loop: idx = 0 .. r9-1 (k = 1 .. r9), 4 doubles each ----
    xor     %ecx, %ecx
1:
    cmp     %r9, %rcx
    jae     2f
    vmovups (%r10,%rcx), %ymm0          # A[k .. k+3]
    vmovups -1(%r10,%rcx), %ymm1        # A[k-1 .. k+2]
    vmovups 1(%r10,%rcx), %ymm2         # A[k+1 .. k+4]
    vmovups (%rdx,%rcx), %ymm3          # A[i, j+1, k ..]
    vmovups (%rsi,%rcx), %ymm4          # A[i, j-1, k ..]
    vmovups (%rdi,%rcx), %ymm5          # A[i+1, j, k ..]
    vmovups (%rax,%rcx), %ymm6          # A[i-1, j, k ..]
    vaddpd  %ymm1, %ymm2, %ymm7         # Ak-1 + Ak+1
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm0, %ymm0, %ymm1         # 2*Ak
    vsubpd  %ymm1, %ymm7, %ymm7         # Dk
    vsubpd  %ymm1, %ymm8, %ymm8         # Dj
    vsubpd  %ymm1, %ymm9, %ymm9         # Di
    vaddpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm9, %ymm7, %ymm7         # Dk + Dj + Di
    vmulpd  %ymm15, %ymm7, %ymm7        # 0.125 * sum
    vaddpd  %ymm0, %ymm7, %ymm7         # Ak + 0.125*(...)
    vmovups %ymm7, (%r11,%rcx)          # B[k .. k+3]
    add     $4, %rcx
    jmp     1b
2:
    # ---- scalar tail: k = r9+1 .. n-2, kept as rcx = k+2 (limit = n) ----
    lea     3(%r9), %rcx
3:
    cmp     %r13, %rcx
    ja      4f
    vmovsd  -3(%r10,%rcx), %xmm0        # Ak
    vmovsd  -4(%r10,%rcx), %xmm1        # Ak-1
    vmovsd  -2(%r10,%rcx), %xmm2        # Ak+1
    vmovsd  -3(%rdx,%rcx), %xmm3        # A[i, j+1, k]
    vmovsd  -3(%rsi,%rcx), %xmm4        # A[i, j-1, k]
    vmovsd  -3(%rdi,%rcx), %xmm5        # A[i+1, j, k]
    vmovsd  -3(%rax,%rcx), %xmm6        # A[i-1, j, k]
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm0, %xmm0, %xmm1         # 2*Ak
    vsubsd  %xmm1, %xmm7, %xmm7         # Dk
    vsubsd  %xmm1, %xmm8, %xmm8         # Dj
    vsubsd  %xmm1, %xmm9, %xmm9         # Di
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, -3(%r11,%rcx)
    add     $1, %rcx
    jmp     3b
4:
    add     %r13, %r10                  # advance to row (i, j+1)
    add     %r13, %r11
    dec     %r8
    jnz     .Lj
    add     %r13, %r10                  # +2n: advance to row (i+1, 1)
    add     %r13, %r11
    dec     %rbp
    jnz     .Li

    xchg    %rbx, %r12                  # swap src/dst for next half-step
    dec     %r15
    jnz     .Lhalf

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size heat3d, .-heat3d
