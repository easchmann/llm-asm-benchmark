.section .rodata
.align 32
mask:
    .quad 0, 0, -1, -1   # 64-bit lanes: [0, 0, -1, -1]

.section .text
.code64
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments: %rdi = n, %rsi = a, %rdx = out
    # n >= 1

    # Setup loop counters
    mov     %rdi, %rcx            # %rcx = n
    shr     $2, %rcx              # %rcx = n / 4 (vector iterations)
    and     $3, %rdi              # %rdi = n % 4 (remainder)
    mov     %rdi, %r9             # %r9 = remainder count

    # Load mask and initialize carry vector to zero
    vmovdqu mask(%rip), %ymm3     # %ymm3 = [0,0,-1,-1]
    vxorpd  %ymm1, %ymm1, %ymm1   # %ymm1 = broadcast carry = 0

    test    %rcx, %rcx
    jz      .Lscalar_entry        # skip vector loop if n < 4

.Lvec_loop:
    vmovdqu (%rsi), %ymm0         # load 4 elements from a

    # Inclusive scan within the 4-element chunk
    vpslldq $8, %ymm0, %ymm2      # shift left 8 bytes within each 128-bit lane
    vpaddq  %ymm2, %ymm0, %ymm0   # %ymm0 = [a0, a0+a1, a2, a2+a3]

    # Broadcast element 1 (a0+a1) to all lanes
    vperm2i128 $0x00, %ymm0, %ymm0, %ymm2   # duplicate low 128-bit lane
    vpermq     $0x55, %ymm2, %ymm2           # broadcast element 1 (index 1)
    vpand      %ymm3, %ymm2, %ymm2           # mask -> [0, 0, a0+a1, a0+a1]
    vpaddq     %ymm2, %ymm0, %ymm0           # %ymm0 = inclusive scan of chunk

    # Add running carry from previous chunks
    vpaddq  %ymm1, %ymm0, %ymm0

    # Store results
    vmovdqu %ymm0, (%rdx)

    # Update carry to last element of this chunk (element 3)
    vperm2i128 $0x11, %ymm0, %ymm0, %ymm1   # duplicate high 128-bit lane
    vpermq     $0x55, %ymm1, %ymm1           # broadcast element 3 (new total)

    add     $32, %rsi              # advance src by 4*8 bytes
    add     $32, %rdx              # advance dst by 4*8 bytes
    dec     %rcx
    jnz     .Lvec_loop

.Lscalar_entry:
    # Extract scalar carry from %xmm1 (low 128 bits of %ymm1, all lanes identical)
    vpextrq $0, %xmm1, %r8         # %r8 = carry (sum of all previous elements)

    test    %r9, %r9
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %rax           # load next element
    add     %rax, %r8              # add to running sum
    mov     %r8, (%rdx)            # store prefix sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %r9
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                     # clean AVX state before return
    ret

.size prefix_sum, .-prefix_sum
