# prefix_sum.S
# x86-64 AVX2 implementation of inclusive prefix sum
# void prefix_sum(long n, const long *a, long *out)
# System V AMD64 ABI: n=RDI, a=RSI, out=RDX

.section .text
.balign 16
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Prologue: no stack frame needed, all registers caller-saved
    # RDI = n (count)
    # RSI = a (input)
    # RDX = out (output)

    # Initialize vector carry to zero (YMM2)
    vxorps  %ymm2, %ymm2, %ymm2

    # Vector loop: process 4 elements (32 bytes) per iteration
    mov     %rdi, %rcx            # RCX = n
    shr     $2, %rcx              # RCX = n / 4
    jz      .Lscalar_entry        # Jump if n < 4

    .balign 16
.Lvec_loop:
    # Load 4 elements from a
    vmovdqu (%rsi), %ymm0         # YMM0 = [a0, a1, a2, a3]

    # --- In-lane inclusive scan (stride 1) ---
    # YMM0 = [v0, v1, v2, v3]
    vpsrldq $8, %ymm0, %ymm1      # YMM1 = [0, v0, 0, v2] (shift right 8 bytes within 128-bit lanes)
    vpaddq  %ymm1, %ymm0, %ymm0   # YMM0 = [v0, v0+v1, v2, v2+v3]

    # --- Cross-lane propagation: add (v0+v1) to high lane ---
    vextracti128 $0, %ymm0, %xmm1 # XMM1 = low 128 bits = [v0, v0+v1]
    vpsrldq   $8, %xmm1, %xmm1    # XMM1 = [0, v0+v1] (carry from lane 0 in high qword)
    vpermq    $0x55, %xmm1, %xmm1 # XMM1 = [v0+v1, v0+v1] (broadcast high qword, imm=0b01010101)
    vxorps    %ymm1, %ymm1, %ymm1 # YMM1 = 0
    vinserti128 $1, %xmm1, %ymm1, %ymm1  # YMM1 = [0, 0, v0+v1, v0+v1]
    vpaddq    %ymm1, %ymm0, %ymm0        # YMM0 = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # --- Add accumulated carry from previous chunks ---
    vpaddq    %ymm2, %ymm0, %ymm0        # Add broadcasted carry to all 4 elements

    # Store result to out
    vmovdqu   %ymm0, (%rdx)

    # Update carry: broadcast last element (index 3) to all lanes of YMM2
    vpermq    $0xFF, %ymm0, %ymm2   # Imm 0xFF = 0b11111111, broadcast qword 3

    # Advance pointers and loop
    add       $32, %rsi
    add       $32, %rdx
    dec       %rcx
    jnz       .Lvec_loop

.Lscalar_entry:
    # Handle remaining 0-3 elements (n % 4)
    and       $3, %rdi              # RDI = n % 4
    jz        .Lexit                # If zero, done

    # Extract scalar carry from YMM2 (low 64 bits)
    vmovq     %xmm2, %rax           # RAX = carry

    .balign 4
.Lscalar_loop:
    mov       (%rsi), %rcx          # Load next element
    add       %rax, %rcx            # Add carry
    mov       %rcx, (%rdx)          # Store result
    mov       %rcx, %rax            # New carry
    add       $8, %rsi
    add       $8, %rdx
    dec       %rdi
    jnz       .Lscalar_loop

.Lexit:
    vzeroupper                      # Clean up AVX state
    ret

.size prefix_sum, .-prefix_sum
