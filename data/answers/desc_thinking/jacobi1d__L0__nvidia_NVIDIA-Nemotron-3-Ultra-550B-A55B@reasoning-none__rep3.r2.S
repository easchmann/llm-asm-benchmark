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

    vmovsd .LCONST_3(%rip), %xmm15  # Load constant 1/3.0

.Louter_loop:
    # --- First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i=1..n-2 ---
    # We compute for indices 1..n-2 (stored to B[1]..B[n-2]).
    # Vectorized: process 4 doubles per iteration (ymm, 256-bit).
    xor %rax, %rax             # i = 0 (offset from element 1)
    mov %r11, %rcx             # rcx = n-2
    shr $2, %rcx               # rcx = (n-2)/4
    test %rcx, %rcx
    jz .Lfirst_tail

.Lfirst_vec_loop:
    # Load A[i], A[i+1], A[i+2], A[i+3] (i = rax*4)
    # We need A[i-1], A[i], A[i+1] for first element, etc.
    # Better: load three vectors: A[i..i+3], A[i+1..i+4], A[i+2..i+5]
    vmovupd (%r9,%rax,8), %ymm0         # A[i] .. A[i+3]
    vmovupd 8(%r9,%rax,8), %ymm1        # A[i+1] .. A[i+4]
    vmovupd 16(%r9,%rax,8), %ymm2       # A[i+2] .. A[i+5]
    vaddpd %ymm1, %ymm0, %ymm0          # A[i]+A[i+1] .. A[i+3]+A[i+4]
    vaddpd %ymm2, %ymm0, %ymm0          # sum of three
    vmulpd %ymm15, %ymm0, %ymm0         # multiply by 1/3
    vmovupd %ymm0, (%r10,%rax,8)        # store to B[i]..B[i+3] (i starts at 0 -> B[1]..B[4]? Wait)
    # Note: rax is offset from element 1. So when rax=0, we compute for i=1..4.
    # A[i-1] = A[0], A[i]=A[1], A[i+1]=A[2] for first element.
    # Our loads: A[rax*4 + 1?] Let's check addressing.
    # r9 = A. We want to load A[1+rax*4 -1] = A[rax*4] for first element.
    # So base address for loads should be A + rax*4 (i.e., index rax*4).
    # We used (%r9,%rax,8) -> A[rax*4]. Good.
    # Then A[rax*4+1] .. A[rax*4+4] etc.
    # Store to B[1+rax*4] = (%r10,%rax,8). Good.
    add $4, %rax
    dec %rcx
    jnz .Lfirst_vec_loop

.Lfirst_tail:
    # Handle remaining elements (n-2) % 4
    mov %r11, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .Lfirst_done
    lea (%r9,%rax,8), %r12      # r12 = &A[rax*4] (which is A[i] where i = 1+rax*4 -1? Wait)
    # Actually, we want to compute for indices i = 1 + rax*4 ... up to n-2.
    # Let's just do scalar loop.
    mov %rax, %rdx              # rdx = base index (0-based for vector chunks)
    shl $2, %rdx                # rdx = rax*4 (number of elements already done)
    # i = 1 + rdx
.Lfirst_scalar_loop:
    mov $1, %rax
    add %rdx, %rax              # rax = i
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
    # Same structure, swap A and B roles.
    xor %rax, %rax
    mov %r11, %rcx
    shr $2, %rcx
    test %rcx, %rcx
    jz .Lsecond_tail

.Lsecond_vec_loop:
    vmovupd (%r10,%rax,8), %ymm0        # B[i] .. B[i+3]
    vmovupd 8(%r10,%rax,8), %ymm1       # B[i+1] .. B[i+4]
    vmovupd 16(%r10,%rax,8), %ymm2      # B[i+2] .. B[i+5]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)         # store to A[i]..A[i+3]
    add $4, %rax
    dec %rcx
    jnz .Lsecond_vec_loop

.Lsecond_tail:
    mov %r11, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .Lsecond_done
    mov %rax, %rdx
    shl $2, %rdx
.Lsecond_scalar_loop:
    mov $1, %rax
    add %rdx, %rax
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
.size jacobi1d, .-jacobi1d
.previous
