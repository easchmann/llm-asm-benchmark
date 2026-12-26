    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # We'll use AVX with 256-bit operations.
    # Vector part: process 4 doubles at a time.
    # Scalar part: process remaining elements.

    # Save n and x
    mov     rax, rdi          # rax = n
    mov     rbx, rsi          # rbx = x

    # Compute end of vector part: n & -4
    and     rax, -4           # rax = largest multiple of 4 <= n

    # Broadcast a to ymm0
    vmovsd  xmm1, xmm0
    vbroadcastsd ymm0, xmm1

    # i = 0
    xor     ecx, ecx          # i = 0 (element index)

    # Vector loop
    .vector_loop:
        cmp     rcx, rax
        jge     .vector_done

        # Address: rbx + rcx * 8
        lea     r8, [rbx + rcx*8]

        # Load 4 doubles
        vmovupm256 ymm1, [r8]

        # Multiply by a
        vmulpd ymm1, ymm1, ymm0

        # Store back
        vmovupm256 [r8], ymm1

        # i += 4
        add     ecx, 4
        jmp     .vector_loop

    .vector_done:

    # Scalar loop for remaining elements
    # rcx currently holds the number of elements processed in vector part
    # We need to process from rcx to n-1

    .scalar_loop:
        cmp     rcx, rdi
        jge     .scalar_done

        # Address: rbx + rcx * 8
        lea     r8, [rbx + rcx*8]

        # Load one double
        movsd   xmm1, [r8]

        # Multiply by a (a is in xmm0)
        mulsd   xmm1, xmm0

        # Store back
        movsd   [r8], xmm1

        # i += 1
        inc     rcx
        jmp     .scalar_loop

    .scalar_done:

    # Clear upper bits of ymm registers
    vzeroupper

    ret

    .size scal, .-scal
