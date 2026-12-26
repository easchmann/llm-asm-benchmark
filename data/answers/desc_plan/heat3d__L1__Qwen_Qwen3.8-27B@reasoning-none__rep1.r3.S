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
    sub     $16, %rsp   # keep stack 16-byte aligned (5 pushes = 40 bytes; +16 = 56 which is 8 mod 16? No.
                        # Actually: entry rsp is 16-byte aligned + 8 (return addr). 
                        # push rbp -> rsp-8 (8 mod 16)
                        # push rbx -> rsp-16 (0 mod 16)
                        # push r12 -> rsp-24 (8 mod 16)
                        # push r13 -> rsp-32 (0 mod 16)
                        # push r14 -> rsp-40 (8 mod 16)
                        # push r15 -> rsp-48 (0 mod 16)
                        # So we need to add 0 or 16 to keep it aligned for YMM loads if aligned, but we use unaligned.
                        # However, good practice is to keep stack 16-byte aligned at the start of the function body after prologue.
                        # Let's just allocate enough space.
                        # Current stack depth: 8 (ret) + 8 (rbp) + 5*8 (regs) = 56 bytes from entry point.
                        # Entry rsp is 8 mod 16. 
                        # 56 = 0 mod 8.
                        # Let's just add 16 to be safe for local variables or alignment.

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
    # Fix: Use vinsertf128 with correct syntax.
    # vinsertf128 $1, %xmm0, %ymm1, %ymm2
    # To broadcast a scalar to YMM:
    # 1. Load scalar into XMM register.
    # 2. Use vinsertf128 $1, %xmm_reg, %xmm_reg, %ymm_reg
    #    This puts the XMM value in the high 128 bits and the *lower 128 bits of the second source* in the low 128 bits.
    #    Since we load the same value into the XMM, both halves are identical.

    movabs  $0x3FC0000000000000, %rax  # 0.125
    vmovq   %rax, %xmm0
    vinsertf128 $1, %xmm0, %xmm0, %ymm14 # ymm14 = {0.125, 0.125, 0.125, 0.125}

    movabs  $0x3FC8000000000000, %rax  # 0.25
    vmovq   %rax, %xmm0
    vinsertf128 $1, %xmm0, %xmm0, %ymm15 # ymm15 = {0.25, 0.25, 0.25, 0.25}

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

    # Calculate base offset for (i, j, 1)
    # offset = i * n2_bytes + j * n_bytes + 1 * 8
    mov     %rbx, %rax
    imul    %r9, %rax         # i * n2_bytes
    mov     %rcx, %r10
    imul    %r8, %r10         # j * n_bytes
    add     %r10, %rax        # i*n2_bytes + j*n_bytes
    add     $8, %rax          # + 8 bytes for k=1

    # Pointers
    lea     (%r14, %rax), %r10  # r10 = src_ptr (A[i][j][1])
    lea     (%r15, %rax), %rdi  # rdi = dst_ptr (B[i][j][1])

    # Loop counts
    mov     %r11, %rax
    shr     $2, %rax          # vec_count = (n-2) / 4
    mov     %r11, %rcx
    and     $3, %rcx          # rem = (n-2) % 4

.Lpass1_k_vec:
    test    %rax, %rax
    je      .Lpass1_k_scalar_start

    # Load 7 neighbors for 4 k-values starting at r10
    # Note: r10 points to k=1.
    # We need:
    # center: A[i][j][k]      -> (r10)
    # k+    : A[i][j][k+1]    -> 8(r10)
    # k-    : A[i][j][k-1]    -> -8(r10)  (valid because k>=1, so k-1>=0)
    # i+    : A[i+1][j][k]    -> r10 + n2_bytes
    # i-    : A[i-1][j][k]    -> r10 - n2_bytes (valid because i>=1)
    # j+    : A[i][j+1][k]    -> r10 + n_bytes
    # j-    : A[i][j-1][k]    -> r10 - n_bytes (valid because j>=1)

    vmovupd  (%r10), %ymm2             # center
    vmovupd  8(%r10), %ymm3            # k+
    vmovupd -8(%r10), %ymm4            # k-
    
    # Calculate i+ and i- addresses
    # We can use the index form: (%r10, %r9, 1) is r10 + r9. But r9 is n2_bytes.
    # Wait, (%r10, %r9, 1) means r10 + r9 * 1. This is correct for i+.
    # For i-, we need r10 - r9. We can use a temporary or just calculate.
    # Let's use lea or just add/sub to a temp.
    # Since we are in a tight loop, using a temp register is fine.
    # We have r11 available? No, r11 is n_minus_2. 
    # We have r8, r9.
    # Let's use r11 temporarily? No, r11 is needed for loop bounds later.
    # Let's use %rax? No, %rax is loop counter.
    # Let's use %rcx? No, %rcx is remainder.
    # We have %r10 (src), %rdi (dst).
    # We have %r8, %r9, %r14, %r15, %r12, %r13.
    # We have %rbx (i), %rcx (j loop counter? No, rcx is used for rem here, but also for j loop).
    # Wait, in the inner loop, we are using %rcx for the scalar remainder count.
    # But we are still inside the j-loop where %rcx is the j-index.
    # This is a conflict. I used %rcx for j-index in the outer loop setup.
    # Let's re-verify register usage in the inner loop.
    # Outer loop:
    #   rbx = i
    #   rcx = j
    # Inner loop setup:
    #   rax = vec_count
    #   rcx = rem  <-- OVERWRITES j-index!
    # This is a bug. The j-loop counter is lost.
    # We need a separate register for the scalar count or save j.
    # Let's use %r10? No, r10 is src_ptr.
    # Let's use %r11? No, r11 is n_minus_2.
    # Let's use %r12? No, tsteps.
    # Let's use %r13? No, n.
    # Let's use %r14? No, A base.
    # Let's use %r15? No, B base.
    # We have %rdi (dst), %rax (vec count), %rbx (i), %rcx (j).
    # We have 4 YMM regs for constants (ymm14, ymm15).
    # We have YMM regs ymm2-ymm13 for data.
    # We need a GPR for scalar count.
    # Let's swap %rcx usage.
    # In the j-loop, let's use %r11? No, r11 is constant n-2.
    # Let's use %r10 for j? But r10 is used for pointer in inner loop.
    # Let's re-allocate:
    # i loop: %rbx
    # j loop: %r11? No, r11 is n-2.
    # Let's use %r12 for j? No, r12 is tsteps.
    # Let's use %r13 for j? No, r13 is n.
    # Let's use %r14 for j? No, r14 is A.
    # Let's use %r15 for j? No, r15 is B.
    # Let's use %rdi for j? But rdi is dst ptr in inner loop.
    
    # We need to be more careful.
    # Let's use %rax for i, %rcx for j, %rdx for k_vec_count?
    # Let's restart register allocation for the loops.
    
    # Fixed Register Allocation for Loops:
    # %r12: tsteps
    # %r13: n
    # %r14: A_base
    # %r15: B_base
    # %r8: n_bytes
    # %r9: n2_bytes
    # %r11: n_minus_2
    
    # i loop counter: %rbx
    # j loop counter: %r10  <-- Use r10 for j counter
    # src_ptr: %rdi
    # dst_ptr: %rsi  <-- Use rsi for dst_ptr? rsi was n, but we saved n in r13. Yes.
    # vec_count: %rax
    # scalar_count: %rcx
    
    # Let's rewrite the loop structure with this allocation.

.Lpass1_i_loop:
    mov     $1, %rbx
.Lpass1_i_check:
    cmp     %r11, %rbx
    jg      .Lpass1_done

    mov     $1, %r10    # j = 1
.Lpass1_j_check:
    cmp     %r11, %r10
    jg      .Lpass1_next_i

    # Calculate base offset for (i, j, 1)
    mov     %rbx, %rax
    imul    %r9, %rax         # i * n2_bytes
    mov     %r10, %rcx
    imul    %r8, %rcx         # j * n_bytes
    add     %rcx, %rax        # total offset
    add     $8, %rax          # + 8 bytes for k=1

    lea     (%r14, %rax), %rdi  # rdi = src_ptr (A)
    lea     (%r15, %rax), %rsi  # rsi = dst_ptr (B)

    # Counts
    mov     %r11, %rax
    shr     $2, %rax          # vec_count
    mov     %r11, %rcx
    and     $3, %rcx          # scalar_count

.Lpass1_k_vec:
    test    %rax, %rax
    je      .Lpass1_k_scalar_start

    # Loads from src_ptr (rdi)
    vmovupd  (%rdi), %ymm2             # center
    vmovupd  8(%rdi), %ymm3            # k+
    vmovupd -8(%rdi), %ymm4            # k-
    
    # i+ : rdi + r9
    # i- : rdi - r9
    # j+ : rdi + r8
    # j- : rdi - r8
    # To avoid temp regs for address calc, we can use index form if possible, but subtraction is hard.
    # We can use `lea` to calc address in a temp.
    # We have %r11 available? No.
    # We have %rbx (i), %r10 (j), %rcx (scalar count).
    # Let's use %r11 as temp? No, r11 is n-2.
    # Let's use %rax? No, vec count.
    # Let's use %r12? No, tsteps.
    # Let's use %r13? No, n.
    # Let's use %r14? No, A.
    # Let's use %r15? No, B.
    # We need a GPR temp.
    # We have 16 GPRs.
    # Used: rax, rbx, rcx, rdi, rsi, r8, r9, r10, r11, r12, r13, r14, r15.
    # That's 13.
    # Free: rbp (saved), rbp can't be used for base.
    # We have 3 left: r15 is B. 
    # Actually, we can use `vpermq` or similar? No.
    # We can compute the offsets for i+ and j+ using `lea` into a YMM? No.
    # We can just calculate the addresses in GPRs.
    # Let's use %r11 as a temp? 
    # Wait, we don't need r11 (n-2) inside the inner k-loop.
    # So we can use %r11 as a temp for address calculation.
    # But we need it for the loop bounds check later? No, the bounds check is done at the i/j loop level.
    # So inside the k-loop, %r11 is free.
    # Also %rax is the loop counter.
    # Let's use %r11 for temp address.

    # i+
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
    jnz     .Lpass1_k_vec

.Lpass1_k_scalar_start:
    test    %rcx, %rcx
    je      .Lpass1_next_j

.Lpass1_k_scalar:
    test    %rcx, %rcx
    je      .Lpass1_next_j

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
    jnz     .Lpass1_k_scalar

.Lpass1_next_j:
    inc     %r10
    cmp     %r11, %r10
    jbe     .Lpass1_j_check

.Lpass1_next_i:
    inc     %rbx
    cmp     %r11, %rbx
    jbe     .Lpass1_i_check

.Lpass1_done:
    # Pass 2: Source = B (r15), Dest = A (r14)
    # Same logic, swap source and dest pointers.
    
.Lpass2_i_loop:
    mov     $1, %rbx
.Lpass2_i_check:
    cmp     %r11, %rbx
    jg      .Lpass2_done

    mov     $1, %r10
.Lpass2_j_check:
    cmp     %r11, %r10
    jg      .Lpass2_next_i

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

.Lpass2_k_vec:
    test    %rax, %rax
    je      .Lpass2_k_scalar_start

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
    jnz     .Lpass2_k_vec

.Lpass2_k_scalar_start:
    test    %rcx, %rcx
    je      .Lpass2_next_j

.Lpass2_k_scalar:
    test    %rcx, %rcx
    je      .Lpass2_next_j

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
    jnz     .Lpass2_k_scalar

.Lpass2_next_j:
    inc     %r10
    cmp     %r11, %r10
    jbe     .Lpass2_j_check

.Lpass2_next_i:
    inc     %rbx
    cmp     %r11, %rbx
    jbe     .Lpass2_i_check

.Lpass2_done:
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
