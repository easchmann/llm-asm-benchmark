.section .rodata
.align 32
mask:
    .quad 0, 0, -1, -1   # 64-bit lanes: [0, 0, -1, -1]

.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments: RDI = n, RSI = a, RDX = out
    # n >= 1

    # Setup loop counters
    mov     rcx, rdi            # rcx = n
    shr     rcx, 2              # rcx = n / 4 (vector iterations)
    and     rdi, 3              # rdi = n % 4 (remainder)
    mov     r9, rdi             # r9 = remainder count

    # Load mask and initialize carry vector to zero
    vmovdqu ymm3, [mask]        # ymm3 = [0,0,-1,-1]
    vxorpd  ymm1, ymm1, ymm1    # ymm1 = broadcast carry = 0

    test    rcx, rcx
    jz      .Lscalar_entry      # skip vector loop if n < 4

.Lvec_loop:
    vmovdqu ymm0, [rsi]         # load 4 elements from a

    # Inclusive scan within the 4-element chunk
    vpslldq ymm2, ymm0, 8       # shift left 8 bytes within each 128-bit lane
    vpaddq  ymm0, ymm0, ymm2    # ymm0 = [a0, a0+a1, a2, a2+a3]

    # Broadcast element 1 (a0+a1) to all lanes
    vperm2i128 ymm2, ymm0, ymm0, 0x00   # duplicate low 128-bit lane
    vpermq  ymm2, ymm2, 0x55            # broadcast element 1 (index 1)
    vpand   ymm2, ymm2, ymm3            # mask -> [0, 0, a0+a1, a0+a1]
    vpaddq  ymm0, ymm0, ymm2            # ymm0 = inclusive scan of chunk

    # Add running carry from previous chunks
    vpaddq  ymm0, ymm0, ymm1

    # Store results
    vmovdqu [rdx], ymm0

    # Update carry to last element of this chunk (element 3)
    vperm2i128 ymm1, ymm0, ymm0, 0x11   # duplicate high 128-bit lane
    vpermq  ymm1, ymm1, 0x55            # broadcast element 3 (new total)

    add     rsi, 32              # advance src by 4*8 bytes
    add     rdx, 32              # advance dst by 4*8 bytes
    dec     rcx
    jnz     .Lvec_loop

.Lscalar_entry:
    # Extract scalar carry from ymm1 (all lanes identical)
    vpextrq r8, ymm1, 0          # r8 = carry (sum of all previous elements)

    test    r9, r9
    jz      .Ldone

.Lscalar_loop:
    mov     rax, [rsi]           # load next element
    add     r8, rax              # add to running sum
    mov     [rdx], r8            # store prefix sum
    add     rsi, 8
    add     rdx, 8
    dec     r9
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                   # clean AVX state before return
    ret

.size prefix_sum, .-prefix_sum
