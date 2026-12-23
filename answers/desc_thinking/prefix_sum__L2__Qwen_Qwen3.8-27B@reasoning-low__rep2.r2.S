.text
.globl prefix_sum
.type  prefix_sum, @function
.size  prefix_sum, .-prefix_sum

prefix_sum:
    # System V ABI:
    #   %rdi = n
    #   %rsi = a   (const long *)
    #   %rdx = out (long *)
    #
    # Register plan (all caller-saved):
    #   %rax  = running sum
    #   %rcx  = element index (count processed so far)
    #   %r8   = n & ~3 (vectorized portion length)
    #   %r9   = temp (block sum / remaining count)
    #   %r10  = temp (scalar loop)
    #   %ymm3 = [64, 0, 64, 0]  shift constant (zero low 64 of each 128-bit half)
    #   %ymm4 = [64, 64, 0, 0]  shift constant (zero low 128 bits)
    #   %ymm0 = data
    #   %ymm1 = temp

    # --- setup constants ---
    vmovd    $64, %xmm3                # ymm3 = [64, 0, 0, 0]
    vpermq   $0x44, %ymm3, %ymm3       # ymm3 = [64, 0, 64, 0]
    vpermq   $0x50, %ymm3, %ymm4       # ymm4 = [64, 64, 0, 0]

    # --- initialize ---
    xorq     %rax, %rax                # running_sum = 0
    xorq     %rcx, %rcx                # index = 0
    movq     %rdi, %r8
    andq     $-4, %r8                  # r8 = largest multiple of 4 <= n

    # --- main vectorized loop (4 elements per iteration) ---
1:
    vmovdqu  16(%rsi, %rcx, 8), %ymm0   # ymm0 = [a, b, c, d]

    # 2-wide inclusive prefix sum on both 128-bit halves:
    #   [a, b] -> [a, a+b],  [c, d] -> [c, c+d]
    vpshufd  $0x44, %ymm0, %ymm1        # [a, a, c, c] (broadcast low 64 of each half)
    vpsllvq  %ymm3, %ymm1, %ymm1        # [0, a, 0, c] (zero out first 64 of each half)
    vpaddq   %ymm1, %ymm0, %ymm0        # [a, a+b, c, c+d]

    # Combine halves: add (a+b) to the high half
    vpshufd  $0xEE, %ymm0, %ymm1        # [a+b, a+b, c+d, c+d]
    vpermq   $0x88, %ymm1, %ymm1        # [a+b, a+b, a+b, a+b]
    vpsrlvq  %ymm4, %ymm1, %ymm1        # [0, 0, a+b, a+b]
    vpaddq   %ymm1, %ymm0, %ymm0        # [a, a+b, a+b+c, a+b+c+d]

    # Extract block sum (element 3) and update running sum
    vpextrq  $3, %ymm0, %r9             # r9 = a+b+c+d
    addq     %r9, %rax                  # running_sum += block_sum

    # Add running sum to all 4 elements and store
    vpbroadcastq %rax, %ymm1            # [rs, rs, rs, rs]
    vpaddq     %ymm1, %ymm0, %ymm0      # [rs+a, rs+a+b, rs+a+b+c, rs+a+b+c+d]
    vmovdqu    %ymm0, 16(%rdx, %rcx, 8) # store 4 elements

    addq       $4, %rcx
    cmpq       %r8, %rcx
    jne        1b

    # --- scalar remainder (0 to 3 elements) ---
    movq       %rdi, %r9
    subq       %rcx, %r9                # r9 = n - rcx
    testq      %r9, %r9
    jz         3f

2:
    movq       (%rsi, %rcx, 8), %r10
    addq       %r10, %rax
    movq       %rax, (%rdx, %rcx, 8)
    incq       %rcx
    decq       %r9
    jne        2b

3:
    ret
