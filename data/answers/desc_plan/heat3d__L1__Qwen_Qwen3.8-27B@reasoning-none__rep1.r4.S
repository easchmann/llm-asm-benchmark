# GNU assembler, AT&T syntax, x86-64 Linux
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi: tsteps
# rsi: n
# rdx: A
# rcx: B

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp   # Keep stack 16-byte aligned

    mov     %rdi, %r12        # r12 = tsteps
    mov     %rsi, %r13        # r13 = n
    mov     %rdx, %r14        # r14 = A
    mov     %rcx, %r15        # r15 = B

    # Precompute offsets
    # n_bytes = n * 8
    mov     %r13, %rax
    shl     $3, %rax
    mov     %rax, %r8         # r8 = n_bytes

    # n2_bytes = n * n * 8
    mov     %r13, %rax
    imul    %r13, %rax
    shl     $3, %rax
    mov     %rax, %r9         # r9 = n2_bytes

    # n_minus_2
    mov     %r13, %rax
    sub     $2, %rax
    mov     %rax, %r11        # r11 = n - 2

    # Constants in YMM
    # 0.125 = 0x3FC0000000000000
    # 0.25  = 0x3FC8000000000000
    # vinsertf128 $1, %xmm0, %ymm0, %ymm14
    # This copies the lower 128 bits of ymm0 (from xmm0) into the upper 128 bits,
    # and the lower 128 bits of ymm0 remain in the lower 128 bits.
    movabs  $0x3FC0000000000000, %rax  # 0.125
    vmovq   %rax, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm14 # ymm14 = {0.125, 0.125, 0.125, 0.125}

    movabs  $0x3FC8000000000000, %rax  # 0.25
    vmovq   %rax, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm15 # ymm15 = {0.25, 0.25, 0.25, 0.25}

    # Main Time Loop
.Ltime_loop:
    # Pass 1: Source = A (r14), Dest = B (r15)
    mov     $1, %rbx
.Lp1_i_check:
    cmp     %r11, %rbx
    jg      .Lp1_done

    mov     $1, %r10    # r10 = j
.Lp1_j_check:
    cmp     %r11, %r10
    jg      .Lp1_next_i

    # Calculate base offset for (i, j, 1)
    # offset = i * n2_bytes + j * n_bytes + 1 * 8
    mov     %rbx, %rax
    imul    %r9, %rax         # i * n2_bytes
    mov     %r10, %rcx
    imul    %r8, %rcx         # j * n_bytes
    add     %rcx, %rax        # i*n2_bytes + j*n_bytes
    add     $8, %rax          # + 8 bytes for k=1

    lea     (%r14, %rax), %rdi  # rdi = src_ptr (A)
    lea     (%r15, %rax), %rsi  # rsi = dst_ptr (B)

    # Counts
    mov     %r11, %rax
    shr     $2, %rax          # vec_count = (n-2) / 4
    mov     %r11, %rcx
    and     $3, %rcx          # scalar_count = (n-2) % 4

.Lp1_k_vec:
    test    %rax, %rax
    je      .Lp1_k_scalar_start

    # Loads from src_ptr (rdi)
    vmovupd  (%rdi), %ymm2             # center
    vmovupd  8(%rdi), %ymm3            # k+
    vmovupd -8(%rdi), %ymm4            # k-
    
    # i+ : rdi + r9
    # i- : rdi - r9
    # j+ : rdi + r8
    # j- : rdi - r8
    lea     (%rdi, %r9), %r11
    vmovupd (%r11), %ymm5             # i+
    
    # i-
    sub     %r9, %r11                 # r11 = rdi - r9
    vmovupd (%r11), %ymm6             # i-

    # j+
    lea     (%rdi, %r8), %r11
    vmovupd (%r11), %ymm7             # j+

    # j-
    sub     %r8, %r11                 # r11 = rdi - r8
    vmovupd (%r11), %ymm8             # j-

    # Compute
    vaddpd  %ymm5, %ymm6, %ymm9       # ip + im
    vaddpd  %ymm7, %ymm8, %ymm10      # jp + jm
    vaddpd  %ymm9, %ymm10, %ymm9      # ip + im + jp + jm
    vaddpd  %ymm3, %ymm4, %ymm10      # kp + km
    vaddpd  %ymm9, %ymm10, %ymm9      # sum of 6 neighbors

    vmulpd  %ymm14, %ymm9, %ymm10     # 0.125 * sum
    vmulpd  %ymm15, %ymm2, %ymm9      # 0.25 * center
    vaddpd  %ymm10, %ymm9, %ymm9      # result

    # Store to dst_ptr (rsi)
    vmovupd %ymm9, (%rsi)

    add     $32, %rdi
    add     $32, %rsi
    dec     %rax
    jnz     .Lp1_k_vec

.Lp1_k_scalar_start:
    test    %rcx, %rcx
    je      .Lp1_next_j

.Lp1_k_scalar:
    test    %rcx, %rcx
    je      .Lp1_next_j

    movsd   (%rdi), %xmm2
    movsd   8(%rdi), %xmm3
    movsd   -8(%rdi), %xmm4
    
    lea     (%rdi, %r9), %r11
    movsd   (%r11), %xmm5
    sub     %r9, %r11
    movsd   (%r11), %xmm6
    
    lea     (%rdi, %r8), %r11
    movsd   (%r11), %xmm7
    sub     %r8, %r11
    movsd   (%r11), %xmm8

    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm3, %xmm4, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9

    vmulsd  %xmm14, %xmm9, %xmm10
    vmulsd  %xmm15, %xmm2, %xmm9
    vaddsd  %xmm10, %xmm9, %xmm9

    movsd   %xmm9, (%rsi)

    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Lp1_k_scalar

.Lp1_next_j:
    inc     %r10
    cmp     %r11, %r10
    jbe     .Lp1_j_check

.Lp1_next_i:
    inc     %rbx
    cmp     %r11, %rbx
    jbe     .Lp1_i_check

.Lp1_done:
    # Pass 2: Source = B (r15), Dest = A (r14)
    # Same logic, swap source and dest pointers.
    
    mov     $1, %rbx
.Lp2_i_check:
    cmp     %r11, %rbx
    jg      .Lp2_done

    mov     $1, %r10
.Lp2_j_check:
    cmp     %r11, %r10
    jg      .Lp2_next_i

    mov     %rbx, %rax
    imul    %r9, %rax
    mov     %r10, %rcx
    imul    %r8, %rcx
    add     %rcx, %rax
    add     $8, %rax

    lea     (%r15, %rax), %rdi  # rdi = src_ptr (B)
    lea     (%r14, %rax), %rsi  # rsi = dst_ptr (A)

    mov     %r11, %rax
    shr     $2, %rax
    mov     %r11, %rcx
    and     $3, %rcx

.Lp2_k_vec:
    test    %rax, %rax
    je      .Lp2_k_scalar_start

    vmovupd  (%rdi), %ymm2
    vmovupd  8(%rdi), %ymm3
    vmovupd -8(%rdi), %ymm4
    
    lea     (%rdi, %r9), %r11
    vmovupd (%r11), %ymm5
    sub     %r9, %r11
    vmovupd (%r11), %ymm6

    lea     (%rdi, %r8), %r11
    vmovupd (%r11), %ymm7
    sub     %r8, %r11
    vmovupd (%r11), %ymm8

    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm3, %ymm4, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9

    vmulpd  %ymm14, %ymm9, %ymm10
    vmulpd  %ymm15, %ymm2, %ymm9
    vaddpd  %ymm10, %ymm9, %ymm9

    vmovupd %ymm9, (%rsi)

    add     $32, %rdi
    add     $32, %rsi
    dec     %rax
    jnz     .Lp2_k_vec

.Lp2_k_scalar_start:
    test    %rcx, %rcx
    je      .Lp2_next_j

.Lp2_k_scalar:
    test    %rcx, %rcx
    je      .Lp2_next_j

    movsd   (%rdi), %xmm2
    movsd   8(%rdi), %xmm3
    movsd   -8(%rdi), %xmm4
    
    lea     (%rdi, %r9), %r11
    movsd   (%r11), %xmm5
    sub     %r9, %r11
    movsd   (%r11), %xmm6
    
    lea     (%rdi, %r8), %r11
    movsd   (%r11), %xmm7
    sub     %r8, %r11
    movsd   (%r11), %xmm8

    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm3, %xmm4, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9

    vmulsd  %xmm14, %xmm9, %xmm10
    vmulsd  %xmm15, %xmm2, %xmm9
    vaddsd  %xmm10, %xmm9, %xmm9

    movsd   %xmm9, (%rsi)

    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Lp2_k_scalar

.Lp2_next_j:
    inc     %r10
    cmp     %r11, %r10
    jbe     .Lp2_j_check

.Lp2_next_i:
    inc     %rbx
    cmp     %r11, %rbx
    jbe     .Lp2_i_check

.Lp2_done:
    dec     %r12
    jnz     .Ltime_loop

    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d
