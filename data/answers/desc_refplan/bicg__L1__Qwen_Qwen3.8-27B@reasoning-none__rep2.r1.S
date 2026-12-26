.text
.globl bicg
.type bicg, @function

bicg:
    # Arguments (System V):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

    movq    8(%rsp), %r10          # r into r10

    # ------------------------------------------------------------------
    # Clear s (m doubles) to zero
    # ------------------------------------------------------------------
    # Use rax as pointer, r11 as remaining count
    movq    %rcx, %rax             # rax = s
    movq    %rdi, %r11             # r11 = m

    # Vector clear: 4 doubles at a time
    # Compute vector part: m & ~3
    movq    %r11, %r12             # r12 = m
    andq    $-4, %r12              # r12 = m & ~3 (largest multiple of 4)

    # Clear r12/4 vectors of zeros
    vpxorq  %ymm0, %ymm0, %ymm0    # ymm0 = zero
.Lclr_vec:
    cmpq    $0, %r12
    jle     .Lclr_vec_done
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %r12
    jmp     .Lclr_vec
.Lclr_vec_done:

    # Clear remaining m % 4 scalars
    movq    %r11, %r12
    andq    $3, %r12               # r12 = m % 4
.Lclr_scalar:
    cmpq    $0, %r12
    jle     .Lclr_done
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %r12
    jmp     .Lclr_scalar
.Lclr_done:

    # ------------------------------------------------------------------
    # Precompute: vec_cols = m & ~3, rem_cols = m % 4
    # vec_cols in r11, rem_cols in r12
    # ------------------------------------------------------------------
    movq    %rdi, %r11             # r11 = m
    andq    $-4, %r11              # r11 = m & ~3
    movq    %rdi, %r12
    andq    $3, %r12               # r12 = m % 4

    # Save original s and p pointers for resetting per row
    # r13 = s, r14 = p (callee-saved, will restore)
    movq    %rcx, %r13             # r13 = s (base)
    movq    %r9,  %r14             # r14 = p (base)

    # Main loop over n rows
.Lrow_loop:
    cmpq    $0, %rsi
    jle     .Lrow_done

    # For this row:
    # rdx = current row pointer in A
    # r8  = current q element
    # r10 = current r element
    # ymm2 = dot product accumulator
    # ymm3 = broadcast of r[i]

    vpxorq  %ymm2, %ymm2, %ymm2    # dot = 0
    vbroadcastsd (%r10), %ymm3     # ymm3 = r[i]

    # Set up pointers for column iteration
    movq    %rdx,  %rax            # rax = row pointer
    movq    %r14,  %rbx            # rbx = p pointer
    movq    %r13,  %rcx            # rcx = s pointer
    movq    %r11,  %r11            # r11 = vec_cols (loop counter)

    # Vector part: process 4 doubles at a time
.Lvec_loop:
    cmpq    $0, %r11
    jle     .Lvec_done

    # Load A[i][j..j+3]
    vmovupd (%rax), %ymm4
    # Load p[j..j+3]
    vmovupd (%rbx), %ymm5

    # dot += A * p
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  (%rcx), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)

    # Advance
    addq    $32, %rax
    addq    $32, %rbx
    addq    $32, %rcx
    subq    $4,  %r11
    jmp     .Lvec_loop
.Lvec_done:

    # Scalar part: process remaining rem_cols
    movq    %r12, %r11             # r11 = rem_cols
.Lscalar_loop:
    cmpq    $0, %r11
    jle     .Lscalar_done

    # Load A[i][j]
    vmovsd  (%rax), %xmm4
    # Load p[j]
    vmovsd  (%rbx), %xmm5

    # dot += A[j] * p[j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # s[j] += A[j] * r[i]
    vmulsd  %xmm4, %xmm3, %xmm5
    vaddsd  (%rcx), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx)

    # Advance
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %rcx
    subq    $1, %r11
    jmp     .Lscalar_loop
.Lscalar_done:

    # Reduce ymm2 to scalar sum
    # ymm2: [d0, d1, d2, d3]
    vextractf128 $1, %ymm2, %xmm5    # xmm5 = [d2, d3]
    vaddpd       %xmm5, %xmm2, %xmm2 # xmm2 = [d0+d2, d1+d3]
    vextractf128 $1, %xmm2, %xmm5    # xmm5 = [d1+d3] (upper 64 bits)
    vaddsd       %xmm5, %xmm2, %xmm2 # xmm2 = [d0+d2+d1+d3, ...]

    # Store to q[i]
    vmovsd  %xmm2, (%r8)

    # Advance to next row
    # rdx += m * 8 (next row)
    movq    %rdi, %rax
    shlq    $3, %rax                 # rax = m * 8
    addq    %rax, %rdx               # rdx = next row

    addq    $8,  %r8                 # q++
    addq    $8,  %r10                # r++
    decq    %rsi                     # row count--

    jmp     .Lrow_loop
.Lrow_done:

    # Restore callee-saved registers
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %rbx
    ret

.size bicg, .-bicg
