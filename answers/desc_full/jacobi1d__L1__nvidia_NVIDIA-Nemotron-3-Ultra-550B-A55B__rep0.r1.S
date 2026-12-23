.code64
.section .rodata
.align 8
.LC0:
    .double 0.3333333333333333   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into xmm3 then broadcast to ymm3
    vmovsd  .LC0(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Save arguments into caller-saved registers
    mov %rdi, %r10        # tsteps
    mov %rsi, %r11        # n
    mov %rdx, %r8         # A
    mov %rcx, %r9         # B

    test %r10, %r10
    jle .Lend

.Louter:
    # ---------------------------------------------------------
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # ---------------------------------------------------------
    mov $1, %rax                  # i = 1
    cmp $5, %r11
    jl .Lscalar_B                 # if n < 5, skip vectorized part
    mov %r11, %rdx
    sub $5, %rdx                  # rdx = n-5 (last i for vectorized loop)

.Lvec_B:
    vmovupd -8(%r8,%rax,8), %ymm0   # A[i-1] .. A[i+2]
    vmovupd (%r8,%rax,8), %ymm1     # A[i]   .. A[i+3]
    vmovupd 8(%r8,%rax,8), %ymm2    # A[i+1] .. A[i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)     # store B[i] .. B[i+3]
    add $4, %rax
    cmp %rdx, %rax
    jle .Lvec_B

.Lscalar_B:
    mov %r11, %rdx
    sub $2, %rdx                  # rdx = n-2
    cmp %rdx, %rax
    jg .Ldone_B

.Lscalar_loop_B:
    vmovsd -8(%r8,%rax,8), %xmm0
    vaddsd (%r8,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r8,%rax,8), %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax,8)
    inc %rax
    cmp %rdx, %rax
    jle .Lscalar_loop_B

.Ldone_B:
    # ---------------------------------------------------------
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # ---------------------------------------------------------
    mov $1, %rax
    cmp $5, %r11
    jl .Lscalar_A
    mov %r11, %rdx
    sub $5, %rdx

.Lvec_A:
    vmovupd -8(%r9,%rax,8), %ymm0   # B[i-1] .. B[i+2]
    vmovupd (%r9,%rax,8), %ymm1     # B[i]   .. B[i+3]
    vmovupd 8(%r9,%rax,8), %ymm2    # B[i+1] .. B[i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)     # store A[i] .. A[i+3]
    add $4, %rax
    cmp %rdx, %rax
    jle .Lvec_A

.Lscalar_A:
    mov %r11, %rdx
    sub $2, %rdx
    cmp %rdx, %rax
    jg .Ldone_A

.Lscalar_loop_A:
    vmovsd -8(%r9,%rax,8), %xmm0
    vaddsd (%r9,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r9,%rax,8), %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rax,8)
    inc %rax
    cmp %rdx, %rax
    jle .Lscalar_loop_A

.Ldone_A:
    dec %r10
    jnz .Louter

.Lend:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
