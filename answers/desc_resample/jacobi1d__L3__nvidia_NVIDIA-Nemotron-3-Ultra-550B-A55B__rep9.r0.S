.section .rodata
.align 8
.LC_one_third:
    .quad 0x3FD5555555555555   # double 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into ymm15 (broadcast to all 4 lanes)
    vbroadcastsd .LC_one_third(%rip), %ymm15

    # Move arguments to volatile registers we keep across loops
    mov %rdi, %r10            # tsteps
    mov %rsi, %r11            # n
    mov %rdx, %r8             # A
    mov %rcx, %r9             # B

.Louter_loop:
    # --- First update: B from A ---
    mov %r8, %rsi             # src = A
    mov %r9, %rdi             # dest = B
    # UPDATE_INTERIOR macro expansion 1
    mov %r11, %rcx
    sub $5, %rcx              # rcx = n-5 (last vectorized index)
    cmp $1, %rcx
    jl 1f                     # skip vectorized if n-5 < 1
    mov $1, %rax              # i = 1
.Lvec_loop1:
    vmovupd -8(%rsi, %rax, 8), %ymm0   # src[i-1 .. i+2]
    vmovupd (%rsi, %rax, 8), %ymm1     # src[i   .. i+3]
    vmovupd 8(%rsi, %rax, 8), %ymm2    # src[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi, %rax, 8)     # dest[i .. i+3]
    add $4, %rax
    cmp %rax, %rcx
    jge .Lvec_loop1
1:
    # Scalar loop for remaining indices
    mov %r11, %rcx
    sub $2, %rcx              # rcx = n-2 (last interior index)
    cmp %rax, %rcx
    jl 2f                     # skip if rax > n-2
.Lscalar_loop1:
    vmovsd -8(%rsi, %rax, 8), %xmm0
    vaddsd (%rsi, %rax, 8), %xmm0, %xmm0
    vaddsd 8(%rsi, %rax, 8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi, %rax, 8)
    inc %rax
    cmp %rax, %rcx
    jge .Lscalar_loop1
2:

    # --- Second update: A from B ---
    mov %r9, %rsi             # src = B
    mov %r8, %rdi             # dest = A
    # UPDATE_INTERIOR macro expansion 2
    mov %r11, %rcx
    sub $5, %rcx
    cmp $1, %rcx
    jl 3f
    mov $1, %rax
.Lvec_loop2:
    vmovupd -8(%rsi, %rax, 8), %ymm0
    vmovupd (%rsi, %rax, 8), %ymm1
    vmovupd 8(%rsi, %rax, 8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi, %rax, 8)
    add $4, %rax
    cmp %rax, %rcx
    jge .Lvec_loop2
3:
    mov %r11, %rcx
    sub $2, %rcx
    cmp %rax, %rcx
    jl 4f
.Lscalar_loop2:
    vmovsd -8(%rsi, %rax, 8), %xmm0
    vaddsd (%rsi, %rax, 8), %xmm0, %xmm0
    vaddsd 8(%rsi, %rax, 8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi, %rax, 8)
    inc %rax
    cmp %rax, %rcx
    jge .Lscalar_loop2
4:

    # Decrement tsteps and repeat
    dec %r10
    jnz .Louter_loop

    ret
.size jacobi1d, .-jacobi1d
