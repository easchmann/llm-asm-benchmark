.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Vector constants
    movl $4, %eax
    vmovd %eax, %xmm0
    vpbroadcastd %xmm0, %ymm0       # ymm0 = {4,4,4,4,4,4,4,4} (unused but kept for symmetry)
    movl $3, %eax
    vmovd %eax, %xmm1
    vpbroadcastd %xmm1, %ymm1       # ymm1 = {3,3,3,3,3,3,3,3} (unused but kept for symmetry)

    xorq %r9, %r9                   # query index t

.L_query_loop:
    cmpq %rdx, %r9
    jge .L_done

    movq (%rcx,%r9,8), %r10         # key = keys[t]

    xorq %r11, %r11                 # lo = 0
    movq %rdi, %r12                 # hi = n

    # Vectorized binary search while (hi - lo > 4)
.L_vec_loop:
    movq %r12, %rax
    subq %r11, %rax                 # rax = hi - lo
    cmpq $4, %rax
    jle .L_scalar_loop

    # mid = floor((lo + hi) / 2), aligned down to multiple of 4
    leaq (%r11,%r12), %rax
    shrq $1, %rax
    andq $-4, %rax
    movq %rax, %r13                 # mid

    # Load 4 elements from sorted[mid]
    vmovdqu (%rsi,%r13,8), %ymm2

    # Compare: mask = (key > sorted)  -> 1 where sorted < key
    vpbroadcastq %r10, %ymm4        # broadcast key
    vpcmpgtq %ymm2, %ymm4, %ymm3    # ymm3 = (key > sorted) ? -1 : 0

    # Extract 4-bit mask: vpmovmskb extracts the top bit of each byte.
    # For int64 comparison, top bit of each 64-bit element is at byte offset 7, 15, 23, 31.
    vpmovmskb %ymm3, %eax           # eax has bits 7,15,23,31 in positions 7,15,23,31
    shrl $7, %eax                   # shift bit 7 to 0, bit 15 to 8, etc.
    andl $0x11111111, %eax          # isolate bits 0,8,16,24
    # compress to 4 bits: multiply by 0x01010101 shifts byte 0 to bits 24-31, etc.
    imull $0x01010101, %eax, %eax
    shrl $24, %eax                  # eax now contains 4-bit mask in low 4 bits
    andl $0xF, %eax                 # ensure only 4 bits

    testl %eax, %eax
    jz .L_vec_all_ge                # all 4 elements >= key -> hi = mid
    cmpl $0xF, %eax
    je .L_vec_all_lt                # all 4 elements < key -> lo = mid + 4

    # Mixed: find first zero bit (first element >= key)
    notl %eax
    andl $0xF, %eax                 # invert mask, 1 where sorted >= key
    bsf %eax, %eax                  # eax = index of first 1 (first >= key)
    leaq (%r13,%rax), %r12          # hi = mid + index
    jmp .L_vec_loop

.L_vec_all_ge:
    movq %r13, %r12                 # hi = mid
    jmp .L_vec_loop

.L_vec_all_lt:
    leaq 4(%r13), %r11              # lo = mid + 4
    jmp .L_vec_loop

# Scalar binary search on [lo, hi)
.L_scalar_loop:
    cmpq %r11, %r12
    je .L_store_result
    leaq (%r11,%r12), %rax
    shrq $1, %rax                   # mid = (lo + hi) / 2
    cmpq (%rsi,%rax,8), %r10
    jg .L_scalar_lo                 # key > sorted[mid] -> lo = mid + 1
    movq %rax, %r12                 # hi = mid
    jmp .L_scalar_loop
.L_scalar_lo:
    leaq 1(%rax), %r11              # lo = mid + 1
    jmp .L_scalar_loop

.L_store_result:
    movq %r11, (%r8,%r9,8)          # idx[t] = lo
    incq %r9
    jmp .L_query_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
