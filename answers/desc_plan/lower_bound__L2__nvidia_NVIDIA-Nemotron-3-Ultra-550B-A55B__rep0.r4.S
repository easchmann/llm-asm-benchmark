.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # System V AMD64 ABI register assignment:
    #   RDI = n (long)
    #   RSI = sorted (const long*)
    #   RDX = q (long)
    #   RCX = keys (const long*)
    #   R8  = idx (long*)

    # Allocate 64 bytes on stack for mids (32 bytes) and gathered sorted values (32 bytes)
    sub     $64, %rsp

    # Move arguments to convenient caller-saved registers
    movq    %rcx, %r9        # R9 = keys pointer
    movq    %r8,  %r10       # R10 = idx pointer
    movq    %rdx, %rcx       # RCX = q (total keys)

    # Broadcast n to YMM0 (YMM_N) and 1 to YMM1 (YMM_ONE)
    vmovq   %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm0          # YMM0 = n in all 4 lanes
    movq    $1, %rax
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1          # YMM1 = 1 in all 4 lanes

    # Compute number of full chunks of 4 keys (use R11 as counter)
    movq    %rcx, %r11
    shrq    $2, %r11                   # R11 = q / 4
    testq   %r11, %r11
    jz      .Lscalar_only              # no full chunks

.Lchunk_loop:
    # Load 4 keys into YMM2
    vmovdqu (%r9), %ymm2               # YMM2 = keys

    # Initialize lo = 0 (YMM3), hi = n (YMM4)
    vpxor   %ymm3, %ymm3, %ymm3        # YMM3 = 0
    vmovdqa %ymm0, %ymm4               # YMM4 = n

.Lwhile_loop:
    # Check if any lane has hi > lo
    vpcmpgtq %ymm3, %ymm4, %ymm5       # YMM5 = (hi > lo)
    vmovmskpd %ymm5, %eax              # extract sign bits (4 bits)
    testl   %eax, %eax
    jz      .Lwhile_done               # all lanes converged

    # mid = (lo + hi) >> 1
    vpaddq  %ymm3, %ymm4, %ymm6        # YMM6 = lo + hi
    vpsrlq  $1, %ymm6, %ymm6           # YMM6 = mid

    # Spill mids to stack [rsp]
    vmovdqu %ymm6, (%rsp)

    # Scalar gather: load sorted[mid[i]] for i=0..3
    # mid0
    movq    (%rsp), %rax
    movq    (%rsi,%rax,8), %rax
    movq    %rax, 32(%rsp)
    # mid1
    movq    8(%rsp), %rax
    movq    (%rsi,%rax,8), %rax
    movq    %rax, 40(%rsp)
    # mid2
    movq    16(%rsp), %rax
    movq    (%rsi,%rax,8), %rax
    movq    %rax, 48(%rsp)
    # mid3
    movq    24(%rsp), %rax
    movq    (%rsi,%rax,8), %rax
    movq    %rax, 56(%rsp)

    # Reload gathered sorted values into YMM7
    vmovdqu 32(%rsp), %ymm7

    # Compare keys > sorted -> mask (true where sorted < key)
    vpcmpgtq %ymm7, %ymm2, %ymm5       # YMM5 = (keys > sorted)

    # mid+1
    vpaddq  %ymm6, %ymm1, %ymm8        # YMM8 = mid + 1

    # lo = mask ? mid+1 : lo
    vpand   %ymm5, %ymm8, %ymm9        # YMM9 = mask & (mid+1)
    vpandn  %ymm5, %ymm3, %ymm8        # YMM8 = ~mask & lo
    vpor    %ymm9, %ymm8, %ymm3        # YMM3 = new lo

    # hi = mask ? hi : mid
    vpand   %ymm5, %ymm4, %ymm9        # YMM9 = mask & hi
    vpandn  %ymm5, %ymm6, %ymm8        # YMM8 = ~mask & mid
    vpor    %ymm9, %ymm8, %ymm4        # YMM4 = new hi

    jmp     .Lwhile_loop

.Lwhile_done:
    # Store results (lo) to idx
    vmovdqu %ymm3, (%r10)

    # Advance pointers
    addq    $32, %r9
    addq    $32, %r10
    decq    %r11
    jnz     .Lchunk_loop

.Lscalar_only:
    # Handle remaining 0-3 keys
    andq    $3, %rcx                   # RCX = q % 4
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    movq    (%r9), %r11                # R11 = key
    xorq    %rax, %rax                 # lo = 0
    movq    %rdi, %rdx                 # hi = n

.Lscalar_search:
    cmpq    %rax, %rdx
    jle     .Lscalar_found             # exit when lo >= hi

    movq    %rax, %r8
    addq    %rdx, %r8
    shrq    $1, %r8                    # mid = (lo + hi) / 2

    cmpq    %r11, (%rsi,%r8,8)         # compare key with sorted[mid]
    jl      .Lscalar_key_greater       # key > sorted[mid] (since cmp is sorted[mid] - key)

    # key <= sorted[mid] -> hi = mid
    movq    %r8, %rdx
    jmp     .Lscalar_search

.Lscalar_key_greater:
    # key > sorted[mid] -> lo = mid + 1
    leaq    1(%r8), %rax
    jmp     .Lscalar_search

.Lscalar_found:
    movq    %rax, (%r10)               # store result
    addq    $8, %r9
    addq    $8, %r10
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    addq    $64, %rsp
    ret

.size lower_bound, .-lower_bound
