    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# Uses AVX2

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved regs
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = sorted
    movq    %rdx, %r14          # r14 = q
    movq    %rcx, %r15          # r15 = keys
    movq    %r8, %rbp           # rbp = idx

    # Outer loop counter
    xorl    %ebx, %ebx          # rbx = t (current key index)

.Louter_loop:
    cmpq    %r14, %rbx          # t < q ?
    jge     .Ldone

    # Determine block size (1..4)
    movq    %r14, %rax
    subq    %rbx, %rax          # rax = q - t
    cmpq    $4, %rax
    jg      .Lfull_block
    jmp     .Lblock_start

.Lfull_block:
    movq    $4, %rax

.Lblock_start:
    # Save block size in r11
    movq    %rax, %r11

    # Initialize low = 0, high = n for all 4 lanes
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = low = 0
    vmovq   %r12, %xmm1
    vpbroadcastq %xmm1, %ymm1            # ymm1 = high = n

.Lsearch_loop:
    # For inactive lanes, force low=high=n so they're "done"
    # ymm9 = active mask: -1 for lanes < block_size, 0 otherwise
    movq    %r11, %rax
    vmovq   %rax, %xmm7
    vpbroadcastq %xmm7, %ymm7           # ymm7 = block_size broadcast
    vmovdqa .Llane_indices(%rip), %ymm8 # ymm8 = [0,1,2,3]
    vpcmpgtq %ymm7, %ymm8, %ymm9        # ymm9 = (block_size > lane_index) ? -1 : 0
    
    vmovq   %r12, %xmm5
    vpbroadcastq %xmm5, %ymm5           # ymm5 = n
    
    # Update low and high for inactive lanes to n
    vpblendvb %ymm9, %ymm0, %ymm5, %ymm0  # low = active ? low : n
    vpblendvb %ymm9, %ymm1, %ymm5, %ymm1  # high = active ? high : n
    
    # Check if all lanes are done
    vpcmpeqq %ymm0, %ymm1, %ymm4        # ymm4 = (low == high) per lane
    vmovmskpd %ymm4, %eax
    andl    $15, %eax
    cmpl    $15, %eax
    je      .Lstore_results

    # Compute mid = (low + high) >> 1
    vpaddq  %ymm0, %ymm1, %ymm2
    vpsrlq  $1, %ymm2, %ymm2            # logical shift (non-negative values)

    # Extract each lane's mid and do scalar loads
    # Lane 0
    vmovq   %xmm2, %rax
    leaq    (%r13,%rax,8), %rcx
    movq    (%rcx), %rdx
    vmovq   %rdx, %xmm3

    # Lane 1
    vpextrq $1, %xmm2, %rax
    leaq    (%r13,%rax,8), %rcx
    movq    (%rcx), %rdx
    vpinsrq $1, %rdx, %xmm3, %xmm3

    # Lane 2
    vextracti128 $1, %ymm2, %xmm4
    vmovq   %xmm4, %rax
    leaq    (%r13,%rax,8), %rcx
    movq    (%rcx), %rdx
    vpinsrq $2, %rdx, %xmm3, %xmm3

    # Lane 3
    vpextrq $1, %xmm4, %rax
    leaq    (%r13,%rax,8), %rcx
    movq    (%rcx), %rdx
    vpinsrq $3, %rdx, %xmm3, %xmm3

    # Load keys for this block
    # key0
    movq    (%r15,%rbx,8), %rdx
    vmovq   %rdx, %xmm4
    # key1
    leaq    1(%rbx), %rax
    movq    (%r15,%rax,8), %rdx
    vpinsrq $1, %rdx, %xmm4, %xmm4
    # key2
    leaq    2(%rbx), %rax
    movq    (%r15,%rax,8), %rdx
    vpinsrq $2, %rdx, %xmm4, %xmm4
    # key3
    leaq    3(%rbx), %rax
    movq    (%r15,%rax,8), %rdx
    vpinsrq $3, %rdx, %xmm4, %xmm4

    # Build full vectors
    vinserti128 $1, %xmm3, %ymm3, %ymm3  # ymm3 = sorted[mid]
    vinserti128 $1, %xmm4, %ymm4, %ymm4  # ymm4 = keys
    
    # Compare sorted[mid] >= key
    vpcmpgtq %ymm4, %ymm3, %ymm10       # ymm10 = (sorted[mid] > key)
    vpcmpeqq %ymm3, %ymm4, %ymm11       # ymm11 = (sorted[mid] == key)
    vpor     %ymm10, %ymm11, %ymm10     # ymm10 = (>=)

    # Compute mid+1 using a vector of ones
    vmovdqa .Lone(%rip), %ymm11         # ymm11 = [1,1,1,1]
    vpaddq   %ymm2, %ymm11, %ymm11      # ymm11 = mid+1

    # high = cond ? mid : high
    vpblendvb %ymm10, %ymm2, %ymm1, %ymm1
    # low = cond ? mid+1 : low
    vpblendvb %ymm10, %ymm11, %ymm0, %ymm0

    jmp     .Lsearch_loop

.Lstore_results:
    # Store results for this block
    # Lane 0
    vmovq   %xmm0, %rax
    movq    %rax, (%rbp,%rbx,8)
    # Lane 1
    vpextrq $1, %xmm0, %rax
    leaq    1(%rbx), %rcx
    movq    %rax, (%rbp,%rcx,8)
    # Lane 2
    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %rax
    leaq    2(%rbx), %rcx
    movq    %rax, (%rbp,%rcx,8)
    # Lane 3
    vpextrq $1, %xmm1, %rax
    leaq    3(%rbx), %rcx
    movq    %rax, (%rbp,%rcx,8)

    # Advance t by block size
    addq    %r11, %rbx
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 32
.Llane_indices:
    .quad 0, 1, 2, 3
.Lone:
    .quad 1, 1, 1, 1
.section .note.GNU-stack,"",@progbits
