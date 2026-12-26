.text
.globl scal
.type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Use rcx as element index for vector loop, rax as end index (multiple of 4)
    # ymm0 = broadcasted a, ymm1 = temporary vector

    test    %rdi, %rdi
    jle     .Lreturn          # n <= 0, nothing to do (though n>=1 per spec)

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute number of elements to process with vectors: n_vec = n & -4
    mov     %rdi, %rax
    and     $-4, %rax         # rax = n_vec (multiple of 4)
    test    %rax, %rax
    je      .Lscalar_loop     # n < 4, skip vector loop

    xor     %rcx, %rcx        # rcx = element index i

.Lvector_loop:
    # Load 4 doubles from x + 8*rcx
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Multiply by a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store back
    vmovupd %ymm1, (%rsi, %rcx, 8)

    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector_loop

.Lscalar_loop:
    # rcx now holds the index of the first unprocessed element (0 to 3 remaining)
    cmp     %rdi, %rcx
    jge     .Lcleanup

    # Use low lane of xmm0 (still holds a) for scalar multiply
.Lscalar_iter:
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi, %rcx, 8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_iter

.Lcleanup:
    vzeroupper                # Clear upper YMM state for legacy SSE code
.Lreturn:
    ret

.size scal, .-scal
