# GNU assembler, AT&T syntax, x86-64 Linux
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi: tsteps
# rsi: n
# rdx: A
# rcx: B

    .text
    .globl heat3d
    .type heat3d, @function
    .align 4

heat3d:
    push    %rbp
    mov     %rsp, %rbp
    sub     $32, %rsp          # Extra stack space (for alignment / general use)
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx

    # Save arguments in callee-saved registers
    mov     %rdi, %r12        # r12 = tsteps
    mov     %rsi, %r13        # r13 = n
    mov     %rdx, %r14        # r14 = A
    mov     %rcx, %r15        # r15 = B

    # Precompute n_bytes and n2_bytes
    mov     %r13, %rax
    shl     $3, %rax           # n * 8
    mov     %rax, %r8          # r8 = n_bytes

    mov     %r13, %rax
    imul    %r13, %rax
    shl     $3, %rax
    mov     %rax, %r9          # r9 = n2_bytes

    # Compute n-2 once
    mov     %r13, %rax
    sub     $2, %rax
    mov     %rax, %r11         # r11 = n_minus_2

    # Precompute constants in YMM registers
    # 0.125 = 0x3FC0000000000000
    # 0.25  = 0x3FC8000000000000
    # Use vbroadcastsd to broadcast a scalar double to all 4 lanes of YMM
    # We need to load the constant into memory first, or use a trick.
    # Since we can't easily put a constant in memory without a data section,
    # and movabs + vmovq + vinsertf128 was the previous plan, let's ensure correct syntax.
    
    # 0.125 in ymm14
    movabs  $0x3FC0000000000000, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd (%rax), %ymm0  # Wait, %rax is the immediate, not a pointer. 
                                 # We cannot broadcast from an immediate.
                                 # We must use vmovq to load into XMM, then vinsertf128 or vbroadcast?
                                 # vbroadcastsd takes a memory operand. 
                                 # Alternative: Use vinsertf128.
    # Let's use a temporary memory location on the stack to hold the constant for broadcast?
    # Or just use the XMM->YMM insertion which is valid.
    # The error was: operand size mismatch for `vinsertf128'.
    # Syntax: vinsertf128 $imm, src1, src2, dest
    # src1 is XMM, src2 is YMM (low 128 bits used for insertion into high 128 if imm=1? No.)
    # vinsertf128 $1, %xmm_src, %ymm_dst, %ymm_dest
    # This inserts the XMM src into the high 128 bits of the YMM dst.
    # So if we want to broadcast, we load into xmm, then insert into itself?
    # If we do vinsertf128 $1, %xmm14, %xmm14, %ymm14, it puts xmm14 in high 128 of ymm14.
    # But the low 128 bits of ymm14 come from xmm14 (the second source's low 128).
    # So this works for broadcast if we load the constant into xmm14 first.
    
    # Let's redo the constant setup carefully.
    movabs  $0x3FC0000000000000, %rax   # 0.125
    vmovq   %rax, %xmm14                 # Load into xmm14
    vinsertf128 $1, %xmm14, %xmm14, %ymm14 # Broadcast to ymm14
    
    movabs  $0x3FC8000000000000, %rax   # 0.25
    vmovq   %rax, %xmm15                 # Load into xmm15
    vinsertf128 $1, %xmm15, %xmm15, %ymm15 # Broadcast to ymm15

    # Main Time Loop
.Ltime_loop:
    # Pass 1: Source = A (r14), Dest = B (r15)
    mov     $1, %rbx
.Lpass1_i_check:
    cmp     %r11, %rbx
    jg      .Lpass1_done

    mov     $1, %rcx
.Lpass1_j_check:
    cmp     %r11, %rcx
    jg      .Lpass1_next_i

    # Calculate base addresses for interior k=1
    # offset = (i*n + j) * n * 8 = i * n2_bytes + j * n_bytes
    mov     %rbx, %rax
    imul    %r9, %rax         # i * n2_bytes
    mov     %rcx, %r10
    imul    %r8, %r10         # j * n_bytes
    add     %r10, %rax        # i*n2_bytes + j*n_bytes
    add     $8, %rax          # k=1 offset (1 double = 8 bytes)

    mov     %rax, %r10
    add     %r14, %r10        # r10 = A_ptr (src)
    
    mov     %rax, %rdi
    add     %r15, %rdi        # rdi = B_ptr (dst)

    # Inner k loop
    # Count = n-2. Vectorize by 4.
    mov     %r11, %rax        # n-2
    shr     $2, %rax          # vec_count = (n-2)/4
    mov     %r11, %rcx
    and     $3, %rcx          # rem = (n-2)%4

    # r10 = A_ptr, rdi = B_ptr
.Lpass1_k_vec:
    test    %rax, %rax
    je      .Lpass1_k_scalar_start

    # Load neighbors from A (r10)
    vmovupd (%r10), %ymm2             # center
    vmovupd 8(%r10), %ymm3            # k+
    vmovupd -8(%r10), %ymm4           # k-
    vmovupd (%r10, %r9, 1), %ymm5     # i+
    mov     %r10, %r11
    sub     %r9, %r11
    vmovupd (%r11), %ymm6             # i-
    vmovupd (%r10, %r8, 1), %ymm7     # j+
    mov     %r10, %r11
    sub     %r8, %r11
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

    # Store to B (rdi)
    vmovupd %ymm9, (%rdi)

    add     $32, %r10
    add     $32, %rdi
    dec     %rax
    jnz     .Lpass1_k_vec

.Lpass1_k_scalar_start:
    test    %rcx, %rcx
    je      .Lpass1_next_j

.Lpass1_k_scalar:
    test    %rcx, %rcx
    je      .Lpass1_next_j

    movsd   (%r10), %xmm2
    movsd   8(%r10), %xmm3
    movsd   -8(%r10), %xmm4
    movsd   (%r10, %r9, 1), %xmm5
    mov     %r10, %r11
    sub     %r9, %r11
    movsd   (%r11), %xmm6
    movsd   (%r10, %r8, 1), %xmm7
    mov     %r10, %r11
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

    movsd   %xmm9, (%rdi)

    add     $8, %r10
    add     $8, %rdi
    dec     %rcx
    jnz     .Lpass1_k_scalar

.Lpass1_next_j:
    inc     %rcx
    cmp     %r11, %rcx
    jbe     .Lpass1_j_check

.Lpass1_next_i:
    inc     %rbx
    cmp     %r11, %rbx
    jbe     .Lpass1_i_check

.Lpass1_done:
    # Pass 2: Source = B (r15), Dest = A (r14)
    mov     $1, %rbx
.Lpass2_i_check:
    cmp     %r11, %rbx
    jg      .Lpass2_done

    mov     $1, %rcx
.Lpass2_j_check:
    cmp     %r11, %rcx
    jg      .Lpass2_next_i

    mov     %rbx, %rax
    imul    %r9, %rax
    mov     %rcx, %r10
    imul    %r8, %r10
    add     %r10, %rax
    add     $8, %rax

    mov     %rax, %r10
    add     %r15, %r10        # r10 = B_ptr (src)

    mov     %rax, %rdi
    add     %r14, %rdi        # rdi = A_ptr (dst)

    mov     %r11, %rax
    shr     $2, %rax
    mov     %r11, %rcx
    and     $3, %rcx

.Lpass2_k_vec:
    test    %rax, %rax
    je      .Lpass2_k_scalar_start

    vmovupd (%r10), %ymm2
    vmovupd 8(%r10), %ymm3
    vmovupd -8(%r10), %ymm4
    vmovupd (%r10, %r9, 1), %ymm5
    mov     %r10, %r11
    sub     %r9, %r11
    vmovupd (%r11), %ymm6
    vmovupd (%r10, %r8, 1), %ymm7
    mov     %r10, %r11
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

    vmovupd %ymm9, (%rdi)

    add     $32, %r10
    add     $32, %rdi
    dec     %rax
    jnz     .Lpass2_k_vec

.Lpass2_k_scalar_start:
    test    %rcx, %rcx
    je      .Lpass2_next_j

.Lpass2_k_scalar:
    test    %rcx, %rcx
    je      .Lpass2_next_j

    movsd   (%r10), %xmm2
    movsd   8(%r10), %xmm3
    movsd   -8(%r10), %xmm4
    movsd   (%r10, %r9, 1), %xmm5
    mov     %r10, %r11
    sub     %r9, %r11
    movsd   (%r11), %xmm6
    movsd   (%r10, %r8, 1), %xmm7
    mov     %r10, %r11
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

    movsd   %xmm9, (%rdi)

    add     $8, %r10
    add     $8, %rdi
    dec     %rcx
    jnz     .Lpass2_k_scalar

.Lpass2_next_j:
    inc     %rcx
    cmp     %r11, %rcx
    jbe     .Lpass2_j_check

.Lpass2_next_i:
    inc     %rbx
    cmp     %r11, %rbx
    jbe     .Lpass2_i_check

.Lpass2_done:
    dec     %r12
    jnz     .Ltime_loop

    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    add     $32, %rsp
    pop     %rbp
    ret

    .size heat3d, .-heat3d
