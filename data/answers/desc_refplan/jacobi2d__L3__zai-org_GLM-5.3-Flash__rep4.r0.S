# void jacobi2d(long tsteps, long n, double *A, double *B)
# Repeatedly: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
# for interior elements, then the same from B back into A. Borders untouched.

    .text
    .globl jacobi2d
    .type  jacobi2d, @function
jacobi2d:
    push %rbx
    push %r12

    # rdi = 2 * tsteps half-steps
    lea (%rdi,%rdi), %rdi

    # ymm15 = 0.2 broadcast
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

.Lhalf:
    # Row pointers for this half-step:
    #   rbx = source row i-1 (row 0), r10 = source row i (row 1),
    #   r12 = source row i+1 (row 2), r11 = destination row i (row 1)
    mov %rdx, %rbx
    mov %rdx, %r10
    mov %rdx, %r12
    mov %rcx, %r11
    lea (%r10,%rsi,8), %r10          # r10 = src + 8n  (row 1)
    lea (%r12,%rsi,8), %r12
    lea (%r12,%rsi,8), %r12          # r12 = src + 16n (row 2)
    lea (%r11,%rsi,8), %r11          # r11 = dst + 8n  (row 1)

    mov $1, %r8                      # row index i = 1

.Lrow:
    # Vector ionic limit: rax = 1 + ((n-2) & -4)
    lea -2(%rsi), %rax
    and $-4, %rax
    lea 1(%rax), %rax

    mov $1, %r9                      # column index j = 1

.Lvloop:
    cmp %rax, %r9
    jae .Lsinit
    # sum = centre + left + right + up + down
    vmovupd (%r10,%r9,8), %ymm0      # centre
    vmovupd -8(%r10,%r9,8), %ymm1    # left
    vmovupd 8(%r10,%r9,8), %ymm2     # right
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1      # up
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1      # down
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    add $4, %r9
    jmp .Lvloop

.Lsinit:
    lea -1(%rsi), %rax               # scalar limit = n-1 (columns up to n-2)

.Lsloop:
    cmp %rax, %r9
    jae .Lrowdone
    vmovsd (%r10,%r9,8), %xmm0       # centre
    vmovsd -8(%r10,%r9,8), %xmm1     # left
    vmovsd 8(%r10,%r9,8), %xmm2      # right
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd (%rbx,%r9,8), %xmm1       # up
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r12,%r9,8), %xmm1       # down
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r9,8)
    inc %r9
    jmp .Lsloop

.Lrowdone:
    # Advance the four row pointers by 8*n bytes
    mov %rsi, %rax
    shl $3, %rax
    add %rax, %r10
    add %rax, %rbx
    add %rax, %r12
    add %rax, %r11

    inc %r8
    lea -1(%rsi), %rax               # rows processed while i < n-1 (i <= n-2)
    cmp %rax, %r8
    jb .Lrow

    # Swap source (rdx) and destination (rcx) for the next half-step
    mov %rdx, %rax
    mov %rcx, %rdx
    mov %rax, %rcx

    dec %rdi
    jnz .Lhalf

    pop %r12
    pop %rbx
    vzeroupper
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.2
