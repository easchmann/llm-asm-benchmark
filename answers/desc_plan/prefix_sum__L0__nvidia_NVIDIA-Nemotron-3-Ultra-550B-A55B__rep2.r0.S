.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # RDI = n (number of elements, >= 1)
    # RSI = a (input array)
    # RDX = out (output array)

    xorq    %rax, %rax            # running sum s = 0
    movq    %rdi, %rcx            # RCX = n
    shrq    $2, %rcx              # RCX = n / 4 (vector loop count)
    andq    $3, %rdi              # RDI = n % 4 (remainder 0..3)
    movq    %rdi, %r8             # R8 = remainder

    testq   %rcx, %rcx
    jz      .Lscalar_start        # if no full vectors, jump to scalar loop

.Lvector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 elements (32 bytes) from a

    # Extract the four 64-bit integers from YMM0
    vmovq   %xmm0, %r9            # element 0 (low 64 bits of low 128-bit lane)
    vpextrq $1, %xmm0, %r10       # element 1 (high 64 bits of low 128-bit lane)
    vextracti128 $1, %ymm0, %xmm1 # extract high 128-bit lane to XMM1
    vmovq   %xmm1, %r11           # element 2 (low 64 bits of high lane)
    vpextrq $1, %xmm1, %rdi       # element 3 (high 64 bits of high lane) -> reuse RDI

    # Inclusive prefix sum with running sum in RAX
    addq    %rax, %r9             # s += a[0]
    movq    %r9, (%rdx)           # out[0] = s
    addq    %r9, %r10             # s += a[1]
    movq    %r10, 8(%rdx)         # out[1] = s
    addq    %r10, %r11            # s += a[2]
    movq    %r11, 16(%rdx)        # out[2] = s
    addq    %r11, %rdi            # s += a[3]
    movq    %rdi, 24(%rdx)        # out[3] = s
    movq    %rdi, %rax            # update running sum to last element

    addq    $32, %rsi             # advance input pointer by 32 bytes (4 * 8)
    addq    $32, %rdx             # advance output pointer by 32 bytes
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_start:
    testq   %r8, %r8
    jz      .Ldone                # remainder == 0, we are done

    # Handle 1st remainder element
    movq    (%rsi), %r9
    addq    %rax, %r9
    movq    %r9, (%rdx)
    movq    %r9, %rax
    decq    %r8
    jz      .Ldone

    # Handle 2nd remainder element
    addq    $8, %rsi
    addq    $8, %rdx
    movq    (%rsi), %r9
    addq    %rax, %r9
    movq    %r9, (%rdx)
    movq    %r9, %rax
    decq    %r8
    jz      .Ldone

    # Handle 3rd remainder element
    addq    $8, %rsi
    addq    $8, %rdx
    movq    (%rsi), %r9
    addq    %rax, %r9
    movq    %r9, (%rdx)
    # running sum updated in RAX but not needed further

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
