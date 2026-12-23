.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Prologue: allocate 64 bytes on stack for spilling mids and gathered values
    subq    $64, %rsp

    # ------------------------------------------------------------
    # Register assignment (System V AMD64 ABI):
    #   RDI = n (long)
    #   RSI = sorted (const long*)
    #   RDX = q (long)
    #   RCX = keys (const long*)
    #   R8  = idx (long*)
    #
    # We will use:
    #   R10 = keys pointer (running)
    #   R11 = idx  pointer (running)
    #   R9  = chunk count (q/4)
    #   RCX = remainder count (q%4)
    #   RAX, RDX, R8, R9, R10, R11 = temporaries in scalar part
    #   YMM0 = broadcast n
    #   YMM1 = broadcast 1
    #   YMM2 = keys (4 lanes)
    #   YMM3 = lo
    #   YMM4 = hi
    #   YMM5 = mid
    #   YMM6 = mask
    #   YMM7 = sorted values (gathered)
    #   YMM8 = tmp
    #   YMM9 = tmp2
    # ------------------------------------------------------------

    # Broadcast constants
    vpbroadcastq    %rdi, %ymm0          # YMM0 = n
    movq            $1, %rax
    vpbroadcastq    %rax, %ymm1          # YMM1 = 1

    # Set up pointers and loop counts
    movq            %rcx, %r10           # R10 = keys
    movq            %r8,  %r11           # R11 = idx
    movq            %rdx, %rcx           # RCX = q
    movq            %rcx, %r9
    shrq            $2, %r9              # R9  = q/4 (chunk count)
    andq            $3, %rcx             # RCX = q%4 (remainder)

    # ------------------------------------------------------------
    # Vectorised binary search: process 4 keys per iteration
    # ------------------------------------------------------------
    testq           %r9, %r9
    jz              .Lscalar_loop

.Lchunk_loop:
    vmovdqu         (%r10), %ymm2        # load 4 keys -> YMM2
    vpxor           %ymm3, %ymm3, %ymm3  # YMM3 (lo) = 0
    vmovdqa         %ymm0, %ymm4         # YMM4 (hi) = n

.Lwhile_loop:
    # mask = (hi > lo)
    vpcmpgtq        %ymm3, %ymm4, %ymm6  # YMM6 = (hi > lo) ? -1 : 0
    vmovmskpd       %ymm6, %eax
    testl           %eax, %eax
    jz              .Lwhile_done

    # mid = (lo + hi) >> 1
    vpaddq          %ymm3, %ymm4, %ymm5  # YMM5 = lo + hi
    vpsrlq          $1, %ymm5, %ymm5     # YMM5 = mid

    # Spill mids to stack for scalar gather
    vmovdqu         %ymm5, (%rsp)

    # Scalar gather: load sorted[mid[i]] for i=0..3
    movq            (%rsp), %rax
    movq            (%rsi,%rax,8), %rax
    movq            %rax, 32(%rsp)
    movq            8(%rsp), %rax
    movq            (%rsi,%rax,8), %rax
    movq            %rax, 40(%rsp)
    movq            16(%rsp), %rax
    movq            (%rsi,%rax,8), %rax
    movq            %rax, 48(%rsp)
    movq            24(%rsp), %rax
    movq            (%rsi,%rax,8), %rax
    movq            %rax, 56(%rsp)

    # Reload gathered sorted values
    vmovdqu         32(%rsp), %ymm7      # YMM7 = sorted[mid]

    # mask = (key > sorted[mid])  (signed comparison)
    vpcmpgtq        %ymm7, %ymm2, %ymm6  # YMM6 = (keys > sorted)

    # tmp = mid + 1
    vpaddq          %ymm5, %ymm1, %ymm8  # YMM8 = mid + 1

    # lo = mask ? mid+1 : lo
    vpand           %ymm6, %ymm8, %ymm8        # YMM8 = mask & (mid+1)
    vpandn          %ymm6, %ymm3, %ymm9        # YMM9 = ~mask & lo
    vpor            %ymm8, %ymm9, %ymm3        # YMM3 = new lo

    # hi = mask ? hi : mid
    vpand           %ymm6, %ymm4, %ymm8        # YMM8 = mask & hi
    vpandn          %ymm6, %ymm5, %ymm9        # YMM9 = ~mask & mid
    vpor            %ymm8, %ymm9, %ymm4        # YMM4 = new hi

    jmp             .Lwhile_loop

.Lwhile_done:
    vmovdqu         %ymm3, (%r11)       # store 4 results (lo)
    addq            $32, %r10           # advance keys pointer
    addq            $32, %r11           # advance idx pointer
    decq            %r9
    jnz             .Lchunk_loop

    # ------------------------------------------------------------
    # Scalar binary search for remaining 0..3 keys
    # ------------------------------------------------------------
.Lscalar_loop:
    testq           %rcx, %rcx
    jz              .Ldone

.Lscalar_loop_body:
    movq            (%r10), %r8         # key
    xorq            %rax, %rax          # lo = 0
    movq            %rdi, %rdx          # hi = n

.Lscalar_search:
    cmpq            %rax, %rdx
    jge             .Lscalar_done
    movq            %rax, %r9
    addq            %rdx, %r9
    shrq            $1, %r9             # mid = (lo+hi)/2
    cmpq            %r8, (%rsi,%r9,8)
    jg              .Lscalar_lo
    movq            %r9, %rdx           # hi = mid
    jmp             .Lscalar_search

.Lscalar_lo:
    leaq            1(%r9), %rax        # lo = mid+1
    jmp             .Lscalar_search

.Lscalar_done:
    movq            %rax, (%r11)        # store result
    addq            $8, %r10
    addq            $8, %r11
    decq            %rcx
    jnz             .Lscalar_loop_body

.Ldone:
    addq            $64, %rsp
    ret

.size lower_bound, .-lower_bound
