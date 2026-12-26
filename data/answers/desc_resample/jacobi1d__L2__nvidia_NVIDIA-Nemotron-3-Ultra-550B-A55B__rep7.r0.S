.section .rodata.cst32
.align 32
.Lone_third:
    .quad 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555

.section .text
.globl jacobi1d
.type jacobi1d, @function
.p2align 4
jacobi1d:
    # Save callee-saved registers
    push %r12
    push %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r10            # tsteps counter
    mov %rsi, %rax
    sub $2, %rax              # interior = n - 2
    mov %rax, %r12
    shr $2, %r12              # vec_count = interior / 4
    and $3, %rax
    mov %rax, %r13            # remainder = interior % 4
    mov %rdx, %r8             # A base pointer
    mov %rcx, %r9             # B base pointer
    vmovapd .Lone_third(%rip), %ymm15   # broadcast 1.0/3.0

.Louter:
    # -------- Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 --------
    mov $1, %rdi              # start index = 1
    test %r12, %r12
    jz .Lstep1_scalar
    mov %r12, %rcx            # vector loop counter
.Lvec_loop1:
    vmovupd -8(%r8,%rdi,8), %ymm0   # A[i-1 .. i+2]
    vmovupd (%r8,%rdi,8), %ymm1     # A[i .. i+3]
    vmovupd 8(%r8,%rdi,8), %ymm2    # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0     # multiply by 1/3
    vmovupd %ymm0, (%r9,%rdi,8)     # store to B[i .. i+3]
    add $4, %rdi
    dec %rcx
    jnz .Lvec_loop1

.Lstep1_scalar:
    mov %r13, %rcx            # remainder counter
    test %rcx, %rcx
    jz .Lstep2
.Lscalar_loop1:
    vmovsd -8(%r8,%rdi,8), %xmm0
    vaddsd (%r8,%rdi,8), %xmm0, %xmm0
    vaddsd 8(%r8,%rdi,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rdi,8)
    inc %rdi
    dec %rcx
    jnz .Lscalar_loop1

    # -------- Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 --------
.Lstep2:
    mov $1, %rdi              # reset index to 1
    test %r12, %r12
    jz .Lstep2_scalar
    mov %r12, %rcx
.Lvec_loop2:
    vmovupd -8(%r9,%rdi,8), %ymm0   # B[i-1 .. i+2]
    vmovupd (%r9,%rdi,8), %ymm1     # B[i .. i+3]
    vmovupd 8(%r9,%rdi,8), %ymm2    # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdi,8)     # store to A[i .. i+3]
    add $4, %rdi
    dec %rcx
    jnz .Lvec_loop2

.Lstep2_scalar:
    mov %r13, %rcx
    test %rcx, %rcx
    jz .Louter_next
.Lscalar_loop2:
    vmovsd -8(%r9,%rdi,8), %xmm0
    vaddsd (%r9,%rdi,8), %xmm0, %xmm0
    vaddsd 8(%r9,%rdi,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rdi,8)
    inc %rdi
    dec %rcx
    jnz .Lscalar_loop2

.Louter_next:
    dec %r10
    jnz .Louter

    # Restore callee-saved registers
    pop %r13
    pop %r12
    ret

.size jacobi1d, .-jacobi1d
