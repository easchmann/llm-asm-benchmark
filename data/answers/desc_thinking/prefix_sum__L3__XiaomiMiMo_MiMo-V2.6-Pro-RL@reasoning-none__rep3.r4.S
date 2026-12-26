    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # Arguments:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Handle n < 4 with simple scalar code
    cmpq    $4, %rdi
    jl      .Lscalar_proc

    # --- Scalar Prologue (Indices 0..3) ---
    movq    (%rsi), %rax            # cum = a[0]
    movq    %rax, (%rdx)            # out[0] = cum
    movq    8(%rsi), %rcx           # t = a[1]
    addq    %rax, %rcx              # t += cum
    movq    %rcx, 8(%rdx)           # out[1] = t
    movq    16(%rsi), %rax          # u = a[2]
    addq    %rcx, %rax              # u += t
    movq    %rax, 16(%rdx)          # out[2] = u
    movq    24(%rsi), %rcx          # v = a[3]
    addq    %rax, %rcx              # v += u
    movq    %rcx, 24(%rdx)          # out[3] = v

    # rcx = sum of a[0..3] = carry
    subq    $4, %rdi                # remaining count
    jle     .Ldone

    addq    $32, %rsi               # a += 4
    addq    $32, %rdx               # out += 4

    vmovq   %rcx, %xmm7
    vpbroadcastq %xmm7, %ymm7       # ymm7 = [carry; 4]

    cmpq    $4, %rdi
    jb      .Lscalar_tail

.Lloop:
    vmovdqu (%rsi), %ymm1           # ymm1 = [a, b, c, d]
    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = zero

    # Step 1: Within-lane prefix sum (shift right by 1 qword per 128-bit lane)
    # Each 128-bit lane independently: [x, y] -> [0, x] then add -> [x, x+y]
    vpalignr $8, %ymm1, %ymm3, %ymm2   # ymm2 = [0, a, 0, c]
    vpaddq   %ymm2, %ymm1, %ymm1        # ymm1 = [a, a+b, c, c+d]

    # Step 2: Propagate lane 1's sum to lanes 2 and 3
    vpermq   $0x55, %ymm1, %ymm2        # ymm2 = [a+b, a+b, a+b, a+b]
    vpblendd $0xF0, %ymm3, %ymm2, %ymm2 # ymm2 = [0, 0, a+b, a+b]
    vpaddq   %ymm2, %ymm1, %ymm1        # ymm1 = [a, a+b, a+b+c, a+b+c+d]

    # Step 3: Add carry from previous block
    vpaddq   %ymm7, %ymm1, %ymm1        # ymm1 += carry broadcast

    vmovdqu  %ymm1, (%rdx)

    vpermq   $0xFF, %ymm1, %ymm7        # ymm7 = [last, last, last, last]

    addq     $32, %rsi
    addq     $32, %rdx
    subq     $4, %rdi
    cmpq     $4, %rdi
    jae      .Lloop

.Lscalar_tail:
    testq   %rdi, %rdi
    jle     .Ldone
    vmovq   %xmm7, %rcx

.Lscalar_tail_loop:
    movq    (%rsi), %rax
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    movq    %rax, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jg      .Lscalar_tail_loop

.Ldone:
    ret

.Lscalar_proc:
    movq    (%rsi), %rcx
    movq    %rcx, (%rdx)
    decq    %rdi
    jle     .Ldone
    addq    $8, %rsi
    addq    $8, %rdx
    jmp     .Lscalar_tail_loop
