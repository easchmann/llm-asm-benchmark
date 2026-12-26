.code64
.section .rodata
.align 32
one_third:
    .double 0.33333333333333331483  # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
.align 16
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute n_interior = n - 2
    mov     %rsi, %r8
    sub     $2, %r8                   # r8 = n_interior (>=1)
    # Compute vector_chunks = n_interior / 4
    mov     %r8, %r9
    shr     $2, %r9                   # r9 = vector_chunks
    # Broadcast 1/3 to ymm3
    vbroadcastsd one_third(%rip), %ymm3

    # Outer loop over tsteps
    test    %rdi, %rdi
    jz      .Lend
.Louter:
    # ---------- Step 1: B from A ----------
    # Vectorized part: process 4 doubles per iteration
    xor     %r10, %r10                # chunk counter
    mov     %rdx, %r11                # src_ptr = A (points to A[i-1])
    lea     8(%rcx), %rax             # dst_ptr = B + 8 (points to B[i])
.Lvec_loop1:
    cmp     %r9, %r10
    jge     .Lvec_done1
    vmovupd (%r11), %ymm0             # A[i-1 .. i+2]
    vmovupd 8(%r11), %ymm1            # A[i .. i+3]
    vmovupd 16(%r11), %ymm2           # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0       # multiply by 1/3
    vmovupd %ymm0, (%rax)             # store to B[i .. i+3]
    add     $32, %r11                 # advance src_ptr by 4 elements
    add     $32, %rax                 # advance dst_ptr by 4 elements
    inc     %r10
    jmp     .Lvec_loop1
.Lvec_done1:

    # Scalar remainder
    mov     %r9, %r10
    shl     $2, %r10                  # processed = vector_chunks * 4
    mov     %r8, %r11
    sub     %r10, %r11                # remainder count
    jz      .Lscalar_done1
    lea     (%rdx,%r10,8), %rsi       # src_ptr = A + processed
    lea     8(%rcx,%r10,8), %rax      # dst_ptr = B + 8 + processed*8
    xor     %r10, %r10                # scalar index
.Lscalar_loop1:
    vmovsd  (%rsi), %xmm0             # A[i-1]
    vmovsd  8(%rsi), %xmm1            # A[i]
    vmovsd  16(%rsi), %xmm2           # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)             # B[i]
    add     $8, %rsi
    add     $8, %rax
    inc     %r10
    cmp     %r11, %r10
    jl      .Lscalar_loop1
.Lscalar_done1:

    # ---------- Step 2: A from B ----------
    # Vectorized part
    xor     %r10, %r10
    mov     %rcx, %r11                # src_ptr = B
    lea     8(%rdx), %rax             # dst_ptr = A + 8
.Lvec_loop2:
    cmp     %r9, %r10
    jge     .Lvec_done2
    vmovupd (%r11), %ymm0
    vmovupd 8(%r11), %ymm1
    vmovupd 16(%r11), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %r11
    add     $32, %rax
    inc     %r10
    jmp     .Lvec_loop2
.Lvec_done2:

    # Scalar remainder
    mov     %r9, %r10
    shl     $2, %r10
    mov     %r8, %r11
    sub     %r10, %r11
    jz      .Lscalar_done2
    lea     (%rcx,%r10,8), %rsi
    lea     8(%rdx,%r10,8), %rax
    xor     %r10, %r10
.Lscalar_loop2:
    vmovsd  (%rsi), %xmm0
    vmovsd  8(%rsi), %xmm1
    vmovsd  16(%rsi), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rsi
    add     $8, %rax
    inc     %r10
    cmp     %r11, %r10
    jl      .Lscalar_loop2
.Lscalar_done2:

    # Next time step
    dec     %rdi
    jnz     .Louter
.Lend:
    ret
.size jacobi1d, .-jacobi1d
