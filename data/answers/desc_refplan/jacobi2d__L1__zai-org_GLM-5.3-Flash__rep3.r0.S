# void jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V, AVX only (no AVX-512).

    .text
    .globl jacobi2d
    .type  jacobi2d, @function
jacobi2d:
    # tsteps: rdi, n: rsi, A: rdx, B: rcx
    push %rbx
    push %r12

    # ymm15 = 0.2 broadcast
    vbroadcastsd .LC02d(%rip), %ymm15

    # each full step is two half-steps (A->B, then B->A)
    add %rdi, %rdi

.Lhalf:
    # rdx = current source, rcx = current destination
    # r10 = src + 8n      (source row i   , starting i = 1)
    # rbx = src           (source row i-1 , starting row 0)
    # r12 = src + 16n     (source row i+1 , starting row 2)
    # r11 = dst + 8n      (destination row i)
    lea (%rdx,%rsi,8), %r10
    mov %rdx, %rbx
    lea (%rdx,%rsi,8), %r12
    lea (%r12,%rsi,8), %r12
    lea (%rcx,%rsi,8), %r11

    # rows i = 1 .. n-2  =>  n-2 rows (n >= 3, so at least one)
    lea -2(%rsi), %r8

.Lrow:
    # rax = 1 + ((n-2) & ~3): end of the 4-wide vector part
    lea -2(%rsi), %rax
    and $-4, %rax
    lea 1(%rax), %rax

    mov $1, %r9                  # j = 1

.Lvec:
    cmp %rax, %r9
    jae .Lscal
    # sum = centre + left + right + below(i+1) + above(i-1); *0.2
    vmovupd (%r10,%r9,8), %ymm0          # A[i][j..j+3]
    vmovupd -8(%r10,%r9,8), %ymm1        # A[i][j-1..j+2]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1         # A[i][j+1..j+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm2          # A[i+1][j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1          # A[i-1][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)          # B[i][j..j+3]
    add $4, %r9
    jmp .Lvec

.Lscal:
    # rax = n - 1: scalar loop runs for j < n-1, i.e. j up to n-2
    lea -1(%rsi), %rax

.Lsc:
    cmp %rax, %r9
    jae .Lrowdone
    vmovsd (%r10,%r9,8), %xmm0           # A[i][j]
    vaddsd -8(%r10,%r9,8), %xmm0, %xmm0  # + A[i][j-1]
    vaddsd 8(%r10,%r9,8), %xmm0, %xmm0   # + A[i][j+1]
    vaddsd (%r12,%r9,8), %xmm0, %xmm0    # + A[i+1][j]
    vaddsd (%rbx,%r9,8), %xmm0, %xmm0    # + A[i-1][j]
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%r9,8)           # B[i][j]
    inc %r9
    jmp .Lsc

.Lrowdone:
    # advance all four row pointers by 8*n bytes
    lea (%r10,%rsi,8), %r10
    lea (%rbx,%rsi,8), %rbx
    lea (%r12,%rsi,8), %r12
    lea (%r11,%rsi,8), %r11
    dec %r8
    jnz .Lrow

    # swap source and destination for the next half-step
    mov %rdx, %rax
    mov %rcx, %rdx
    mov %rax, %rcx

    dec %rdi
    jnz .Lhalf

    pop %r12
    pop %rbx
    vzeroupper
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC02d:
    .double 0.2
