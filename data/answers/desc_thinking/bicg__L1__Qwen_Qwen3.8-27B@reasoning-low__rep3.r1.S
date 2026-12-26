.text
.globl bicg
.type bicg, @function
bicg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11

    # Arguments (System V AMD64 ABI):
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, [rsp+56] = r

    mov %rdi, %r11          # m
    mov %rsi, %r12          # n
    mov %rdx, %rbx          # A
    mov %rcx, %r14          # s
    mov %r8,  %r15          # q
    mov %r9,  %rbp          # p
    mov 56(%rsp), %r13      # r

    # === Step 1: Zero s (m doubles) ===
    vxorps %ymm0, %ymm0, %ymm0
    mov %r11, %rax
    shr $2, %rax            # rax = m / 4
    mov %r14, %rcx
    test %rax, %rax
    jz .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%rcx)
    add $32, %rcx
    dec %rax
    jnz .Lzero_vec
.Lzero_scalar:
    mov %r11, %rax
    and $3, %rax            # rax = m % 4
    test %rax, %rax
    jz .Lstart_main
    vmovsd %xmm0, (%rcx)
    dec %rax
    jz .Lstart_main
    vmovsd %xmm0, 8(%rcx)
    dec %rax
    jz .Lstart_main
    vmovsd %xmm0, 16(%rcx)
.Lstart_main:

    # === Step 2: Main loop over rows ===
    mov %rbx, %rax          # rax = A row pointer
    mov %r13, %rcx          # rcx = r pointer
    mov %r15, %rdx          # rdx = q pointer
                            # r12 = n (row counter)

.Lrow_loop:
    test %r12, %r12
    jz .Lend

    # Broadcast r[i] to all lanes
    vbroadcastsd (%rcx), %ymm4

    # Zero dot-product accumulator
    vxorps %ymm0, %ymm0, %ymm0

    # Setup inner loop pointers
    mov %rax, %r9           # r9  = A + i*m + j
    mov %rbp, %r10          # r10 = p + j
    mov %r14, %rsi          # rsi = s + j
    mov %r11, %r8           # r8  = m (columns remaining)

.Linner_vec:
    cmp $4, %r8
    jb .Linner_scalar

    vmovupd (%r9), %ymm1       # A[j..j+3]
    vmovupd (%r10), %ymm2      # p[j..j+3]
    vmovupd (%rsi), %ymm3      # s[j..j+3]

    # dot += A * p
    vmulpd %ymm2, %ymm1, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    # s += r_i * A
    vmulpd %ymm4, %ymm1, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    # Store updated s
    vmovupd %ymm3, (%rsi)

    # Advance pointers
    add $32, %r9
    add $32, %r10
    add $32, %rsi
    sub $4, %r8
    jmp .Linner_vec

.Linner_scalar:
    test %r8, %r8
    jz .Ldot_reduce

    # --- Scalar element 1 ---
    vmovsd (%r9), %xmm1
    vmovsd (%r10), %xmm2
    vmulsd %xmm2, %xmm1, %xmm5
    addsd %xmm5, %xmm0
    vmovsd (%rsi), %xmm3
    vmulsd %xmm4, %xmm1, %xmm5
    addsd %xmm5, %xmm3
    vmovsd %xmm3, (%rsi)
    add $8, %r9
    add $8, %r10
    add $8, %rsi
    dec %r8
    jz .Ldot_reduce

    # --- Scalar element 2 ---
    vmovsd (%r9), %xmm1
    vmovsd (%r10), %xmm2
    vmulsd %xmm2, %xmm1, %xmm5
    addsd %xmm5, %xmm0
    vmovsd (%rsi), %xmm3
    vmulsd %xmm4, %xmm1, %xmm5
    addsd %xmm5, %xmm3
    vmovsd %xmm3, (%rsi)
    add $8, %r9
    add $8, %r10
    add $8, %rsi
    dec %r8
    jz .Ldot_reduce

    # --- Scalar element 3 ---
    vmovsd (%r9), %xmm1
    vmovsd (%r10), %xmm2
    vmulsd %xmm2, %xmm1, %xmm5
    addsd %xmm5, %xmm0
    vmovsd (%rsi), %xmm3
    vmulsd %xmm4, %xmm1, %xmm5
    addsd %xmm5, %xmm3
    vmovsd %xmm3, (%rsi)

.Ldot_reduce:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [c, d]
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = [a+c, b+d, ?, ?]
    movhlps %xmm0, %xmm1              # xmm1[63:0] = b+d
    addsd %xmm1, %xmm0                # xmm0[63:0] = (a+c)+(b+d)

    # Store q[i]
    vmovsd %xmm0, (%rdx)

    # Advance outer-loop pointers
    leaq (%rax, %r11, 8), %rax       # A_row += m * 8
    add $8, %rcx                      # r_ptr  += 8
    add $8, %rdx                      # q_ptr  += 8
    dec %r12
    jmp .Lrow_loop

.Lend:
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size bicg, .-bicg
