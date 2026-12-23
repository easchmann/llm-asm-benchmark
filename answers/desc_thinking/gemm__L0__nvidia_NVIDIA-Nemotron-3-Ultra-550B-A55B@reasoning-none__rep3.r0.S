.section .text
.globl gemm
.type gemm, @function

gemm:
    # RDI=ni, RSI=nj, RDX=nk, XMM0=alpha, XMM1=beta
    # R8=C, R9=A, [rsp+8]=B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %r8,  %r12        # C
    movq    %r9,  %rbx        # A
    movq    56(%rsp), %r11    # B (56 = 6*8 saved regs + 8 return addr)

    # Broadcast alpha to YMM0, beta to YMM1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    testq   %r15, %r15
    jle     .Ldone

    xorq    %rdi, %rdi        # i = 0
.Louter_i:
    # RDI = i
    # r12 = C, rbx = A, r11 = B
    leaq    (%r12,%rdi,8), %r10   # C + i*nj*8  (will add j*8 later)
    leaq    (%rbx,%rdi,8), %r9    # A + i*nk*8  (will add k*8 later)
    # Scale row i of C by beta
    xorq    %rsi, %rsi        # j = 0
.Lscale_j:
    cmpq    %r14, %rsi
    jge     .Lscale_done
    vmovupd (%r10,%rsi,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rsi,8)
    addq    $4, %rsi
    jmp     .Lscale_j
.Lscale_done:
    # Handle remainder for scaling
    movq    %r14, %rax
    andq    $3, %rax
    jz      .Lk_loop_start
    movq    %r14, %rsi
    subq    %rax, %rsi
.Lscale_rem:
    cmpq    %r14, %rsi
    jge     .Lk_loop_start
    vmovsd  (%r10,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rsi,8)
    incq    %rsi
    jmp     .Lscale_rem

.Lk_loop_start:
    xorq    %rcx, %rcx        # k = 0
.Lk_loop:
    cmpq    %r13, %rcx
    jge     .Lnext_i

    # Load A[i,k] broadcast
    vmovsd  (%r9,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorq    %rsi, %rsi        # j = 0
.Lj_loop:
    leaq    (%rsi,%rsi,2), %rax   # *3 for 3*4=12? No, process 4 per iter
    cmpq    %r14, %rsi
    jge     .Lj_done

    # Load B[k, j:j+3]
    vmovupd (%r11,%rcx,8), %ymm4       # B + k*nj*8 + j*8 -- wait, B is nk x nj, row k: B + k*nj*8
    # Actually B address: r11 + k*nj*8 + j*8
    # We have r11 = B base. Need to compute B + k*nj + j
    # Better: precompute Bk = r11 + k*nj*8 outside j loop
    # Let's restructure: move Bk calc here
    # But we are inside k loop, j loop. For now, assume we can index.
    # Correct addressing: B[k*nj + j] = (%r11, %rcx, 8*nj?) No, nj is variable.
    # Must compute offset: k*nj*8 + j*8. Since nj in r14.
    # Use lea with scaled index: (%r11, %rcx, 8) is wrong.
    # We need multiplicative offset. Use imul or repeated add.
    # Since nj is runtime, we cannot use scaled addressing directly unless we use a register for nj*8.
    # Let's keep a register for Bk_ptr = B + k*nj*8, updated each k.
    # We'll restructure loops.

    # --- RESTART with better register allocation ---

    # Registers:
    # r15 = ni, r14 = nj, r13 = nk
    # r12 = C base
    # rbx = A base
    # r11 = B base
    # r10 = nj8 = nj*8 (constant)
    # r9  = nk8 = nk*8? Not needed.
    # Let's compute nj8 = nj*8 once.

    # We'll recompute from top with better plan.

    jmp .Lrestart

# We need to rewrite the whole thing. Let's do it cleanly in the next block.
# But the assembler expects one function. I'll write the complete optimized version now.

.section .text
.globl gemm
.type gemm, @function
gemm:
    # System V AMD64 ABI:
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R8 = C, R9 = A
    # [RSP+8] = B (after return address, but we push 6 regs -> 48 bytes, so B at 8+48=56)
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %r8,  %r12        # C
    movq    %r9,  %rbx        # A
    movq    56(%rsp), %r11    # B

    # Precompute nj8 = nj * 8, nk8 = nk * 8
    leaq    (%r14,%r14,4), %r10   # nj*5
    leaq    (%r10,%r14,2), %r10   # nj*5 + nj*2 = nj*7
    addq    %r14, %r10            # nj*8
    shlq    $3, %r10              # Wait, nj is count of doubles, *8 for bytes. So nj8 = nj*8.
    # Actually: leaq (,%r14,8), %r10  -> nj*8 bytes. Simpler:
    movq    %r14, %r10
    shlq    $3, %r10              # r10 = nj8 = nj * 8 (bytes)

    # Broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta

    testq   %r15, %r15
    jle     .Lexit

    xorq    %rdi, %rdi            # i = 0
.Loop_i:
    # Compute C_i = C + i * nj8
    leaq    (%r12,%rdi,8), %r9    # C + i*nj*8? Wait: C is double*, so C[i*nj + j] = C + (i*nj + j)*8 = C + i*nj8 + j*8.
    # rdi = i, so C_i = r12 + i * nj8. But nj8 in r10.
    leaq    (%r12, %rdi, 8), %rax # Wrong: %rdi*8, not *nj8.
    # Need multiply i * nj8. nj8 in r10.
    imulq   %r10, %rdi, %rax      # rax = i * nj8
    leaq    (%r12, %rax), %r9     # r9 = C_i base

    # Scale C_i by beta
    xorq    %rsi, %rsi            # j = 0
.Lscale_vec:
    cmpq    %r14, %rsi
    jge     .Lscale_rem
    vmovupd (%r9,%rsi,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .Lscale_vec
.Lscale_rem:
    movq    %r14, %rax
    andq    $3, %rax
    jz      .Lk_loop
    leaq    (%r14,%rax), %rcx     # Not needed. Just loop scalar.
    movq    %r14, %rsi
    subq    %rax, %rsi
.Lscale_scalar:
    cmpq    %r14, %rsi
    jge     .Lk_loop
    vmovsd  (%r9,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Lscale_scalar

.Lk_loop:
    xorq    %rcx, %rcx            # k = 0
    # Compute A_i = A + i * nk8
    movq    %r13, %rax
    shlq    $3, %rax              # nk8 = nk*8
    imulq   %rax, %rdi, %r8       # r8 = i * nk8 (reuse r8, was C, but we have r12 for C base)
    leaq    (%rbx, %r8), %r8      # r8 = A_i base

.Lk_iter:
    cmpq    %r13, %rcx
    jge     .Lnext_i

    # Load A[i,k] broadcast
    vmovsd  (%r8,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Compute B_k = B + k * nj8
    imulq   %r10, %rcx, %rax      # rax = k * nj8
    leaq    (%r11, %rax), %rax    # rax = B_k base

    xorq    %rsi, %rsi            # j = 0
.Lj_vec:
    cmpq    %r14, %rsi
    jge     .Lj_rem
    vmovupd (%rax,%rsi,8), %ymm4      # B[k, j:j+3]
    vmovupd (%r9,%rsi,8), %ymm5       # C[i, j:j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm5   # C += alpha * A * B
    vmovupd %ymm5, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .Lj_vec

.Lj_rem:
    movq    %r14, %rdx
    andq    $3, %rdx
    jz      .Lk_inc
    movq    %r14, %rsi
    subq    %rdx, %rsi
.Lj_scalar:
    cmpq    %r14, %rsi
    jge     .Lk_inc
    vmovsd  (%rax,%rsi,8), %xmm4      # B[k,j]
    vmovsd  (%r9,%rsi,8), %xmm5       # C[i,j]
    vfmadd231sd %xmm3, %xmm4, %xmm5   # C += alpha * A * B
    vmovsd  %xmm5, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Lj_scalar

.Lk_inc:
    incq    %rcx
    jmp     .Lk_iter

.Lnext_i:
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .Loop_i

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
