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
    movq    %rcx, %rax             # rax = s
    movq    %rdi, %r11             # r11 = m

    # Vector clear: 4 doubles at a time
    movq    %r11, %r12             # r12 = m
    andq    $-4, %r12              # r12 = m & ~3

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
    # ------------------------------------------------------------------
    movq    %rdi, %r11             # r11 = m
    andq    $-4, %r11              # r11 = m & ~3
    movq    %rdi, %r12
    andq    $3, %r12               # r12 = m % 4

    # Save s and p pointers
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

    # Vector part: process 4 doubles at a time
    movq    %r11, %r15             # r15 = vec_cols (loop counter)
.Lvec_loop:
    cmpq    $0, %r15
    jle     .Lvec_done

    # Load A[i][j..j+3]
    vmovupd (%rax), %ymm4
    # Load p[j..j+3]
    vmovupd (%rbx), %ymm5

    # dot += A * p
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  (%rcx), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)

    # Advance
    addq    $32, %rax
    addq    $32, %rbx
    addq    $32, %rcx
    subq    $4,  %r15
    jmp     .Lvec_loop
.Lvec_done:

    # Scalar part: process remaining rem_cols
    movq    %r12, %r15             # r15 = rem_cols
.Lscalar_loop:
    cmpq    $0, %r15
    jle     .Lscalar_done

    # Load A[i][j]
    vmovsd  (%rax), %xmm4
    # Load p[j]
    vmovsd  (%rbx), %xmm5

    # dot += A[j] * p[j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # s[j] += A[j] * r[i]
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  (%rcx), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx)

    # Advance
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %rcx
    subq    $1, %r15
    jmp     .Lscalar_loop
.Lscalar_done:

    # Reduce ymm2 to scalar sum
    # ymm2: [d0, d1, d2, d3] (little-endian within 128-bit chunks)
    # vextractf128 $1, %ymm2, %xmm5: xmm5 = upper 128 bits = [d2, d3]
    # vaddpd xmm2 + xmm5: [d0+d2, d1+d3]
    # Then horizontal add of the two doubles in xmm2

    vextractf128 $1, %ymm2, %xmm5
    vaddpd       %xmm5, %xmm2, %xmm2
    # xmm2 = [d0+d2, d1+d3]
    # Add the two doubles: extract upper 32 bits? No, we need upper 64 bits of xmm2
    # Actually xmm2 is 128-bit: [low_double, high_double]
    # We want to add low_double and high_double
    # Use vpermilpd to swap, or just extract high double
    # Move the upper double to a temporary
    # We can use: 
    #   vextractf128 $1, %xmm2, %xmm5 won't work because xmm2 is already 128-bit
    # Instead: 
    #   movhlps or use pshufd
    # Simpler: 
    #   vpermilpd $1, %xmm2, %xmm5  # swap: xmm5 = [d1+d3, d0+d2]
    #   vaddsd %xmm5, %xmm2, %xmm2  # xmm2[0] += xmm5[0] => (d0+d2) + (d1+d3)
    # Wait, vaddsd adds only the low doubles. So we need:
    #   vpermilpd $1, %xmm2, %xmm5  # xmm5 = [d1+d3, d0+d2]
    #   vaddsd %xmm5, %xmm2, %xmm2  # xmm2[0] = (d0+d2) + (d1+d3)
    vpermilpd  $1, %xmm2, %xmm5
    vaddsd     %xmm5, %xmm2, %xmm2
    # xmm2 low double = total sum

    # Store to q[i]
    vmovsd  %xmm2, (%r8)

    # Advance to next row
    # rdx += m * 8 (next row)
    movq    %rdi, %rax
    shlq    $3, %rax                 # rax = m * 8
    addq    %rax, %rdx               # rdx = next row

    addq    $8,  %r8                 # q++
    addq    $8, %r10                # r++
    decq    %rsi                     # row count--

    jmp     .Lrow_loop
.Lrow_done:

    vzeroupper
    ret

.size bicg, .-bicg
