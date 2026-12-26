# jacobi2d(long tsteps, long n, double *A, double *B)
#
# Performs tsteps Jacobi sweeps on an n x n field.  Each sweep consists of
# two half-steps: B <- 0.2*(5-point stencil of A), then A <- stencil of B.
# Only interior elements (1 <= i, j <= n-2) are written; the border
# rows/columns of both arrays keep their initial values.
#
# GNU assembler, AT&T syntax, System V x86-64, AVX (256-bit) only.

    .section .rodata
    .align 32
.Lc02:
    .double 0.2, 0.2, 0.2, 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Register usage (System V):
#   rdi = tsteps -> doubled to 2*tsteps half-step iterations (counted down)
#   rsi = n
#   rdx = current source base, rcx = current destination base (swapped via
#         xchg after every half-step)
#   rbx = source row i-1, r10 = source row i, r12 = source row i+1
#   r11 = destination row i ; all four advance by 8*n bytes per row
#   r8  = row countdown, r9 = column index j, rax = column bound
#   ymm15 = 0.2 broadcast, ymm0 = temporary
jacobi2d:
    push %rbx
    push %r12

    vmovupd .Lc02(%rip), %ymm15     # ymm15 = {0.2,0.2,0.2,0.2}

    add %rdi, %rdi                  # 2 * tsteps half-steps
.Lhalf_top:
    # Set up row pointers for the first interior row (i = 1).
    mov %rdx, %rbx                  # source row 0   (i-1)
    lea (%rdx, %rsi, 8), %r10       # source row 1   (i)      + 8*n
    lea (%r10, %rsi, 8), %r12       # source row 2   (i+1)    + 16*n
    lea (%rcx, %rsi, 8), %r11       # destination row 1

    lea -3(%rsi), %r8               # n-2 rows, counted with dec/jns
.Lrow_loop:
    # rax = 1 + ((n-2) & -4): exclusive upper bound for vector columns.
    lea -2(%rsi), %rax
    and $-4, %rax
    inc %rax
    mov $1, %r9d                    # j = 1

.Lvec_loop:
    cmp %rax, %r9                   # while (j < bound)
    jae .Lscalar_prep
    vmovupd (%r10, %r9, 8), %ymm0             # centre
    vaddpd -8(%r10, %r9, 8), %ymm0, %ymm0     # + left
    vaddpd 8(%r10, %r9, 8), %ymm0, %ymm0      # + right
    vaddpd (%r12, %r9, 8), %ymm0, %ymm0       # + row i+1
    vaddpd (%rbx, %r9, 8), %ymm0, %ymm0       # + row i-1
    vmulpd %ymm15, %ymm0, %ymm0               # * 0.2
    vmovupd %ymm0, (%r11, %r9, 8)
    add $4, %r9
    jmp .Lvec_loop

.Lscalar_prep:
    lea -1(%rsi), %rax              # scalar bound: j < n-1
.Lscalar_loop:
    cmp %rax, %r9
    jae .Lrow_next
    vmovsd (%r10, %r9, 8), %xmm0              # centre
    vaddsd -8(%r10, %r9, 8), %xmm0, %xmm0     # + left
    vaddsd 8(%r10, %r9, 8), %xmm0, %xmm0      # + right
    vaddsd (%r12, %r9, 8), %xmm0, %xmm0       # + row i+1
    vaddsd (%rbx, %r9, 8), %xmm0, %xmm0       # + row i-1
    vmulsd %xmm15, %xmm0, %xmm0               # * 0.2
    vmovsd %xmm0, (%r11, %r9, 8)
    inc %r9
    jmp .Lscalar_loop

.Lrow_next:
    lea (%r10, %rsi, 8), %r10       # advance all four row pointers
    lea (%rbx, %rsi, 8), %rbx       # by 8*n bytes
    lea (%r12, %rsi, 8), %r12
    lea (%r11, %rsi, 8), %r11
    dec %r8
    jns .Lrow_loop

.Lhalf_swap:
    xchg %rdx, %rcx                 # swap source/destination for next half-step
    dec %rdi
    jnz .Lhalf_top

    pop %r12
    pop %rbx
    vzeroupper
    ret

    .size jacobi2d, .-jacobi2d
