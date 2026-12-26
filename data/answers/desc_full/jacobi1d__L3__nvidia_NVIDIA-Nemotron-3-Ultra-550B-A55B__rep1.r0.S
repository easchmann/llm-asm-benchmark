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
    mov     r8, rsi
    sub     r8, 2                   # r8 = n_interior (>=1)
    # Compute vector_chunks = n_interior / 4
    mov     r9, r8
    shr     r9, 2                   # r9 = vector_chunks
    # Broadcast 1/3 to ymm3
    vbroadcastsd ymm3, one_third(%rip)

    # Outer loop over tsteps
    test    rdi, rdi
    jz      .Lend
.Louter:
    # ---------- Step 1: B from A ----------
    # Vectorized part: process 4 doubles per iteration
    xor     r10, r10                # chunk counter
    mov     r11, rdx                # src_ptr = A (points to A[i-1])
    lea     rax, [rcx + 8]          # dst_ptr = B + 8 (points to B[i])
.Lvec_loop1:
    cmp     r10, r9
    jge     .Lvec_done1
    vmovupd ymm0, [r11]             # A[i-1 .. i+2]
    vmovupd ymm1, [r11 + 8]         # A[i .. i+3]
    vmovupd ymm2, [r11 + 16]        # A[i+1 .. i+4]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm3        # multiply by 1/3
    vmovupd [rax], ymm0             # store to B[i .. i+3]
    add     r11, 32                 # advance src_ptr by 4 elements
    add     rax, 32                 # advance dst_ptr by 4 elements
    inc     r10
    jmp     .Lvec_loop1
.Lvec_done1:

    # Scalar remainder
    mov     r10, r9
    shl     r10, 2                  # processed = vector_chunks * 4
    mov     r11, r8
    sub     r11, r10                # remainder count
    jz      .Lscalar_done1
    lea     rsi, [rdx + r10*8]      # src_ptr = A + processed
    lea     rax, [rcx + 8 + r10*8]  # dst_ptr = B + 8 + processed*8
    xor     r10, r10                # scalar index
.Lscalar_loop1:
    vmovsd  xmm0, [rsi]             # A[i-1]
    vmovsd  xmm1, [rsi + 8]         # A[i]
    vmovsd  xmm2, [rsi + 16]        # A[i+1]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm0, xmm0, xmm3
    vmovsd  [rax], xmm0             # B[i]
    add     rsi, 8
    add     rax, 8
    inc     r10
    cmp     r10, r11
    jl      .Lscalar_loop1
.Lscalar_done1:

    # ---------- Step 2: A from B ----------
    # Vectorized part
    xor     r10, r10
    mov     r11, rcx                # src_ptr = B
    lea     rax, [rdx + 8]          # dst_ptr = A + 8
.Lvec_loop2:
    cmp     r10, r9
    jge     .Lvec_done2
    vmovupd ymm0, [r11]
    vmovupd ymm1, [r11 + 8]
    vmovupd ymm2, [r11 + 16]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm3
    vmovupd [rax], ymm0
    add     r11, 32
    add     rax, 32
    inc     r10
    jmp     .Lvec_loop2
.Lvec_done2:

    # Scalar remainder
    mov     r10, r9
    shl     r10, 2
    mov     r11, r8
    sub     r11, r10
    jz      .Lscalar_done2
    lea     rsi, [rcx + r10*8]
    lea     rax, [rdx + 8 + r10*8]
    xor     r10, r10
.Lscalar_loop2:
    vmovsd  xmm0, [rsi]
    vmovsd  xmm1, [rsi + 8]
    vmovsd  xmm2, [rsi + 16]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm0, xmm0, xmm3
    vmovsd  [rax], xmm0
    add     rsi, 8
    add     rax, 8
    inc     r10
    cmp     r10, r11
    jl      .Lscalar_loop2
.Lscalar_done2:

    # Next time step
    dec     rdi
    jnz     .Louter
.Lend:
    ret
.size jacobi1d, .-jacobi1d
