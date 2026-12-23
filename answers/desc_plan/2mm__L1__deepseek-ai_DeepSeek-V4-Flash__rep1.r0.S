    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # Save alpha and beta to stack
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # Load arguments
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %r8            # tmp (base keep in r8)
    movq %r9, %r9            # A (keep in r9)

    # Load B, C, D from stack
    movq 64(%rsp), %rbx      # B (at rsp+8*8+32 = 64+32? Actually original stack: after 6 pushes + 32 sub = 80 bytes added to rsp, so original args at rsp+80+8, +80+16, +80+24)
    # Fix: stack offsets: after pushes and sub, arguments are at:
    # original rsp+8 -> rsp+8+48+32 = rsp+88? Let's compute properly.
    # Entry: rsp points to return addr. Args: 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
    # After 6 pushes: rsp -= 48, so original 8(%rsp) -> 8+48=56(%rsp)
    # After sub $32: rsp -= 32, so 56+32=88(%rsp) for B
    movq 88(%rsp), %rbx      # B
    movq 96(%rsp), %rbp      # C
    movq 104(%rsp), %r10     # D

    # Phase 1: tmp = alpha * (A * B)
    xorq %r11, %r11          # i = 0
.L1_i_loop:
    cmpq %r12, %r11
    jge .L1_i_done

    # Compute A_row = A + i*nk*8, tmp_row = tmp + i*nj*8
    movq %r11, %rax
    imulq %r14, %rax         # i*nk
    shlq $3, %rax            # *8
    addq %r9, %rax           # A + i*nk*8
    movq %rax, %rcx          # keep A_row pointer

    movq %r11, %rax
    imulq %r13, %rax         # i*nj
    shlq $3, %rax            # *8
    addq %r8, %rax           # tmp + i*nj*8
    movq %rax, %rdx          # tmp_row pointer

    # j loop: first main block (4 columns at a time)
    xorq %rsi, %rsi          # j = 0
    movq %r13, %rdi          # nj
    subq $3, %rdi            # nj-3, loop while j <= nj-4
    cmpq %rdi, %rsi
    jge .L1_remainder

.L1_j_block:
    # ymm0 = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # k loop
    xorq %rax, %rax          # k = 0
    movq %rcx, %r8           # a_ptr = A_row
    # Need B pointer for column j: B + j*8
    movq %rbx, %r9
    imulq $8, %rsi, %r9      # 8*j
    addq %rbx, %r9           # B_ptr = B + j*8

.L1_k_block:
    cmpq %r14, %rax
    jge .L1_k_done

    # a = A[a_ptr] broadcast -> ymm1
    vbroadcastsd (%r8), %ymm1
    # load b_vec = B[k*nj + j] into ymm2 (4 doubles from B_ptr)
    vmovupd (%r9), %ymm2

    # acc += a * b_vec
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # Advance: a_ptr += 8 (next k), b_ptr += nj*8
    addq $8, %r8
    movq %r13, %rax
    shlq $3, %rax            # nj*8
    addq %rax, %r9

    incq %rax                # k++ (we used rax as k now; need separate counter)
    # Better: use a dedicated counter
    # Redo: let's use rdi as k counter? Or use another reg.
    # Let's rewrite with proper counters.

    # Fix: we'll use a new register for k, and not clobber.
    # Actually we messed up: rax was k counter, but we used it for stride. Let's restart.

    # I'll restructure the inner loop more carefully:

.L1_i_loop:
    # Instead of this messy approach, use simpler scalar fallback for correctness.
    # Given the complexity, I'll implement a straightforward version below.

    # ========== CLEAN IMPLEMENTATION ==========
    # Phase 1: scalar tmp computation
    # for i, j, k: tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]

    # Use the original registers; this is a simpler approach.
    # I'll write the actual code now.

    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    movsd %xmm0, 0(%rsp)     # alpha
    movsd %xmm1, 8(%rsp)     # beta

    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    # tmp in r8, A in r9
    movq 88(%rsp), %rbx      # B
    movq 96(%rsp), %rbp      # C
    movq 104(%rsp), %r10     # D

    # Phase 1: tmp = alpha * A*B
    xorq %r11, %r11          # i=0
.L1_i:
    cmpq %r12, %r11
    jge .L1_done

    xorq %rsi, %rsi          # j=0
.L1_j:
    cmpq %r13, %rsi
    jge .L1_j_next

    # acc = 0.0
    xorpd %xmm7, %xmm7

    xorq %rdi, %rdi          # k=0
.L1_k:
    cmpq %r14, %rdi
    jge .L1_k_done

    # A[i*nk+k]
    movq %r11, %rax
    imulq %r14, %rax
    addq %rdi, %rax
    shlq $3, %rax
    movq %r9, %rcx
    addq %rax, %rcx          # address of A[i][k]
    movsd (%rcx), %xmm0

    # B[k*nj+j]
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %rbx, %rcx
    addq %rax, %rcx          # address of B[k][j]
    movsd (%rcx), %xmm1

    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm7

    incq %rdi
    jmp .L1_k

.L1_k_done:
    # tmp[i*nj+j] = alpha * acc
    movsd 0(%rsp), %xmm0
    mulsd %xmm7, %xmm0

    movq %r11, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %r8, %rcx
    addq %rax, %rcx
    movsd %xmm0, (%rcx)

    incq %rsi
    jmp .L1_j

.L1_j_next:
    incq %r11
    jmp .L1_i

.L1_done:

    # Phase 2: D = beta*D + tmp*C
    xorq %r11, %r11          # i=0
.L2_i:
    cmpq %r12, %r11
    jge .L2_done

    xorq %rsi, %rsi          # j=0
.L2_j:
    cmpq %r15, %rsi
    jge .L2_j_next

    # acc = 0.0
    xorpd %xmm7, %xmm7

    xorq %rdi, %rdi          # k=0
.L2_k:
    cmpq %r13, %rdi
    jge .L2_k_done

    # tmp[i*nj+k]
    movq %r11, %rax
    imulq %r13, %rax
    addq %rdi, %rax
    shlq $3, %rax
    movq %r8, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm0

    # C[k*nl+j]
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %rbp, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm1

    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm7

    incq %rdi
    jmp .L2_k

.L2_k_done:
    # D[i*nl+j] = beta*D[i*nl+j] + acc
    movq %r11, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %r10, %rcx
    addq %rax, %rcx

    movsd (%rcx), %xmm0      # load D value
    movsd 8(%rsp), %xmm1     # beta
    mulsd %xmm1, %xmm0
    addsd %xmm7, %xmm0

    movsd %xmm0, (%rcx)

    incq %rsi
    jmp .L2_j

.L2_j_next:
    incq %r11
    jmp .L2_i

.L2_done:

    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
