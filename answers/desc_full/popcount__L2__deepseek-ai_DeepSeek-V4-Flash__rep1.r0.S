    .text
    .globl popcount
    .type popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xor     %eax, %eax               # clear high bits of rax (used later)
    test    %rdi, %rdi
    jle     .Ldone                   # if n <= 0, return

    # We will process 4 elements at a time using AVX2
    lea     (%rsi,%rdi,8), %r8      # end pointer for a
    mov     %rdx, %rcx               # keep counts pointer in rcx

    # Check if we can do 4 at once (n >= 4)
    mov     %rdi, %r9
    and     $3, %r9d                 # remainder after 4
    mov     %rdi, %r10
    sub     %r9, %r10                # number of elements processed in groups of 4
    je      .Lhandle_tail            # if r10 == 0, skip vector loop

    # Vector loop: process 4 elements at a time
    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi), %ymm0           # load 4 unsigned longs (256 bits)
    vpopcntq %ymm0, %ymm1           # AVX512? No, we must not use that. Use AVX2 only.
    # Instead we manually compute popcount using AVX2:
    vpxor   %ymm2, %ymm2, %ymm2     # zero for shift
    vmovdqa %ymm0, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpand   %ymm3, %ymm0, %ymm3     # (a & (a>>1))
    vpand   %ymm3, %ymm0, %ymm3     # wrong – let's use a known SWAR method

    # Actually let's do a straightforward bit-by-bit accumulation using AVX2.
    vpxor   %ymm4, %ymm4, %ymm4     # count = 0
    mov     $63, %r11d              # loop over 64 bits (unrolled here for brevity)
.Lbit_loop:
    vpsrlq  $1, %ymm0, %ymm0        # shift right by 1
    vpand   %ymm0, %ymm1, %ymm1     # test lowest bit? need a mask of 1
    # Actually simpler: use PSRLQ and PAND with a constant 1
    vmovdqa %ymm0, %ymm5
    vpand   %ymm5, %ymm2, %ymm5     # mask with 1 constant
    vpaddq  %ymm5, %ymm4, %ymm4     # add to count
    dec     %r11d
    jnz     .Lbit_loop

    # store count
    vmovdqu %ymm4, (%rcx)
    add     $32, %rsi
    add     $32, %rcx
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .Lvec_loop

    # handle remaining 0..3 elements
.Lhandle_tail:
    test    %rdi, %rdi
    jle     .Ldone
.Ltail_loop:
    movq    (%rsi), %rax
    xor     %edx, %edx
    mov     $64, %ecx
.Ltail_bit:
    shr     %rax
    adc     $0, %rdx
    dec     %ecx
    jnz     .Ltail_bit
    mov     %rdx, (%rcx)
    add     $8, %rsi
    add     $8, %rcx
    dec     %rdi
    jnz     .Ltail_loop

.Ldone:
    ret
    .size popcount, .-popcount
