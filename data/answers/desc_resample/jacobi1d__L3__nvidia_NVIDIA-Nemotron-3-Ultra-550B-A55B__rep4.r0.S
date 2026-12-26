.section .rodata
.align 8
.LC1_3:
    .double 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r8          # tsteps counter
    mov %rsi, %r9          # n
    mov %rdx, %r10         # A
    mov %rcx, %r11         # B

    # Load 1/3.0 into ymm0 (broadcast to all 4 lanes)
    vmovsd .LC1_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Guard: n >= 3 (specified, but safe)
    cmp $3, %r9
    jl .Lend

.Ltsteps_loop:
    # ---------- Update B from A ----------
    mov $1, %rdx                 # i = 1
    mov %r9, %rax
    sub $5, %rax                 # n-5 (last index for a full vector of 4)
.Lvec_B_loop:
    cmp %rdx, %rax
    jl .Lvec_B_done
    vmovupd -8(%r10,%rdx,8), %ymm1   # A[i-1 .. i+2]
    vmovupd (%r10,%rdx,8), %ymm2     # A[i   .. i+3]
    vmovupd 8(%r10,%rdx,8), %ymm3    # A[i+1 .. i+4]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rdx,8)     # store B[i .. i+3]
    add $4, %rdx
    jmp .Lvec_B_loop
.Lvec_B_done:
    # Scalar remainder for B
    mov %r9, %rax
    sub $2, %rax                 # n-2 (last interior index)
.Lscalar_B_loop:
    cmp %rdx, %rax
    jl .Lscalar_B_done
    vmovsd -8(%r10,%rdx,8), %xmm1
    vmovsd (%r10,%rdx,8), %xmm2
    vmovsd 8(%r10,%rdx,8), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd .LC1_3(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rdx,8)
    add $1, %rdx
    jmp .Lscalar_B_loop
.Lscalar_B_done:

    # ---------- Update A from B ----------
    mov $1, %rdx
    mov %r9, %rax
    sub $5, %rax
.Lvec_A_loop:
    cmp %rdx, %rax
    jl .Lvec_A_done
    vmovupd -8(%r11,%rdx,8), %ymm1
    vmovupd (%r11,%rdx,8), %ymm2
    vmovupd 8(%r11,%rdx,8), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    add $4, %rdx
    jmp .Lvec_A_loop
.Lvec_A_done:
    mov %r9, %rax
    sub $2, %rax
.Lscalar_A_loop:
    cmp %rdx, %rax
    jl .Lscalar_A_done
    vmovsd -8(%r11,%rdx,8), %xmm1
    vmovsd (%r11,%rdx,8), %xmm2
    vmovsd 8(%r11,%rdx,8), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd .LC1_3(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rdx,8)
    add $1, %rdx
    jmp .Lscalar_A_loop
.Lscalar_A_done:

    dec %r8
    jnz .Ltsteps_loop

.Lend:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
