.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    test %rdi, %rdi
    jle .Lreturn

    mov %rdi, %r8              # r8 = tsteps
    mov %rdx, %r9              # r9 = A
    mov %rcx, %r10             # r10 = B
    mov %rsi, %r11             # r11 = n
    sub $2, %r11               # r11 = n-2 (number of elements to compute)
    jle .Lreturn               # if n < 3, return (should not happen per spec)

    # Broadcast 1/3.0 to all lanes of YMM15
    vmovsd LCONST_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

.Louter_loop:
    # --- First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i=1..n-2 ---
    # Vectorized: process 4 elements at a time (YMM = 4 doubles)
    # rax = index offset in elements (0 means i=1)
    xor %rax, %rax
    mov %r11, %rcx             # rcx = n-2
    shr $2, %rcx               # rcx = (n-2)/4
    test %rcx, %rcx
    jz .Lfirst_tail

.Lfirst_vec_loop:
    # Load A[i-1], A[i], A[i+1], A[i+2]   -> ymm0 (A[rax+0]..A[rax+3])
    # Load A[i],   A[i+1], A[i+2], A[i+3] -> ymm1 (A[rax+1]..A[rax+4])
    # Load A[i+1], A[i+2], A[i+3], A[i+4] -> ymm2 (A[rax+2]..A[rax+5])
    vmovupd (%r9,%rax,8), %ymm0
    vmovupd 8(%r9,%rax,8), %ymm1
    vmovupd 16(%r9,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)   # Store to B[i]..B[i+3] (B[rax+1]..B[rax+4])
    add $4, %rax
    dec %rcx
    jnz .Lfirst_vec_loop

.Lfirst_tail:
    # Handle remaining elements (n-2) % 4
    mov %r11, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .Lfirst_done
    # rax holds number of vector iterations done * 4
    mov %rax, %rdx              # rdx = number of elements already processed
.Lfirst_scalar_loop:
    lea 1(%rdx), %rax           # rax = i = 1 + rdx
    vmovsd -8(%r9,%rax,8), %xmm0    # A[i-1]
    vaddsd (%r9,%rax,8), %xmm0, %xmm0  # + A[i]
    vaddsd 8(%r9,%rax,8), %xmm0, %xmm0 # + A[i+1]
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)      # B[i]
    inc %rdx
    dec %rcx
    jnz .Lfirst_scalar_loop

.Lfirst_done:
    # --- Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i=1..n-2 ---
    xor %rax, %rax
    mov %r11, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .Lsecond_tail

.Lsecond_vec_loop:
    vmovupd (%r10,%rax,8), %ymm0        # B[i-1] .. B[i+2]
    vmovupd 8(%r10,%rax,8), %ymm1       # B[i]   .. B[i+3]
    vmovupd 16(%r10,%rax,8), %ymm2      # B[i+1] .. B[i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)         # Store to A[i] .. A[i+3]
    add $4, %rax
    dec %rcx
    jnz .Lsecond_vec_loop

.Lsecond_tail:
    mov %r11, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .Lsecond_done
    mov %rax, %rdx
.Lsecond_scalar_loop:
    lea 1(%rdx), %rax
    vmovsd -8(%r10,%rax,8), %xmm0
    vaddsd (%r10,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r10,%rax,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax,8)
    inc %rdx
    dec %rcx
    jnz .Lsecond_scalar_loop

.Lsecond_done:
    dec %r8
    jnz .Louter_loop

.Lreturn:
    vzeroupper
    ret

.section .rodata
.align 8
LCONST_3:
    .long 0x55555555, 0x3FD55555  # double 1.0/3.0 = 0x3FD5555555555555
.previous
