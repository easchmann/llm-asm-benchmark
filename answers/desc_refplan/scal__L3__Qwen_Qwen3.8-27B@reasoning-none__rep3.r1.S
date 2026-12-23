.text
.globl scal
.type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    # We need to handle n elements: multiply each x[i] by a

    # Broadcast a to all 4 lanes of ymm0
    vmovddup ymm0, xmm0

    # Compute end of vector part: rax = n & ~3
    mov rax, rdi
    and rax, -4          # rax = n - (n mod 4), i.e., largest multiple of 4 <= n

    # Set up loop for vector part
    # i = 0 (we'll use rcx as counter for number of vector iterations, or index)
    # Let's use rcx as index i (element index)
    mov rcx, 0
    cmp rcx, rax
    jge .scalar_loop

    .vector_loop:
        # Load 4 doubles from x + 8*rcx
        lea rdx, [rsi + rcx*8]
        vmulpd ymm0, ymm0, [rdx]
        vmovpd [rdx], ymm0

        add rcx, 4
        cmp rcx, rax
        jl .vector_loop

    # Scalar loop for remaining elements
    .scalar_loop:
        cmp rcx, rdi
        jge .done

        # x[rcx] = x[rcx] * a (a is in low lane of xmm0)
        lea rdx, [rsi + rcx*8]
        vmulsd xmm0, xmm0, [rdx]
        vmovsd [rdx], xmm0

        inc rcx
        jmp .scalar_loop

    .done:
        vzeroupper
        ret
.size scal, .-scal
