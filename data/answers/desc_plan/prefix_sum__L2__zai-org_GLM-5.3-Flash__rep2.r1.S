# prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 System V Linux.
# AVX2 implementation, block of 4 qwords per iteration with a threaded carry.
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # Args: RDI = n, RSI = a, RDX = out
    mov     %rsi, %r8               # R8 = a pointer (advanced by 32 bytes per block)
    mov     %rdx, %r9               # R9 = out pointer (advanced by 32 bytes per block)
    xor     %r10d, %r10d            # R10 = element index i = 0
    mov     %rdi, %rcx
    and     $-4, %rcx               # RCX = vc = n & ~3  (vector bound)
    vpxor   %xmm7, %xmm7, %xmm7     # YMM7 = zero (for blend-in zeros)
    vpxor   %xmm3, %xmm3, %xmm3     # YMM3 = carry broadcast vector (starts at 0)

.Lvec_loop:
    cmp     %rcx, %r10              # i == vc ?
    je      .Ltail_start
    vmovdqu (%r8), %ymm0            # b = [a_i, a_i+1, a_i+2, a_i+3]
    vpermq  $0x93, %ymm0, %ymm1     # [b3, b0, b1, b2]
    vpblendd $0x03, %ymm7, %ymm1, %ymm1   # [0, b0, b1, b2]
    vpaddq  %ymm0, %ymm1, %ymm1     # s1 = [b0, b0+b1, b1+b2, b2+b3]
    vpermq  $0x4E, %ymm1, %ymm2     # [s1_2, s1_3, s1_0, s1_1]
    vpblendd $0x0F, %ymm7, %ymm2, %ymm2   # [0, 0, s1_0, s1_1]
    vpaddq  %ymm2, %ymm1, %ymm1     # in-block inclusive scan
    vpaddq  %ymm3, %ymm1, %ymm1     # add carry from previous blocks
    vmovdqu %ymm1, (%r9)            # store out[i..i+3]
    vpermq  $0xFF, %ymm1, %ymm3     # broadcast lane 3 -> new carry vector
    add     $32, %r8
    add     $32, %r9
    add     $4, %r10
    jmp     .Lvec_loop

.Ltail_start:
    # vpextrq only accepts an XMM source register, so first reduce the
    # broadcast carry vector down to a single XMM, then extract lane 3.
    vpermq  $0xFF, %ymm3, %ymm0     # copy lane 3 of the carry into all lanes
    vpextrq $0, %xmm0, %r11         # R11 = scalar carry (0 if vector loop never ran)
.Ltail_loop:
    cmp     %rdi, %r10              # i == n ?
    je      .Ldone
    mov     (%r8), %rax
    add     %r11, %rax              # running sum += a[i]
    mov     %rax, (%r9)             # out[i] = running sum
    mov     %rax, %r11
    add     $8, %r8
    add     $8, %r9
    add     $1, %r10
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum
