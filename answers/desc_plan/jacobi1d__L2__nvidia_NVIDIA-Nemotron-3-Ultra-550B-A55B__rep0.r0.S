.section .rodata
.align 32
one_third:
    .double 0.33333333333333331483   # 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Broadcast 1/3 to all four lanes of YMM0 (also sets XMM0 lower 64 bits)
    vbroadcastsd ymm0, one_third(%rip)

    # Initialize loop limits
    mov     r11, rdi          # r11 = tsteps (outer loop counter)
    mov     r9, rsi           # r9 = n
    sub     r9, 5             # r9 = limit_vec = n-5
    mov     r10, rsi
    sub     r10, 2            # r10 = limit_scalar = n-2

outer_loop:
    # ===== First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 =====
    mov     rax, 1            # i = 1
    cmp     rax, r9
    jg      scalar1           # skip vector loop if 1 > n-5

vec_loop1:
    vmovupd ymm1, [rdx + rax*8 - 8]   # A[i-1 .. i+2]
    vmovupd ymm2, [rdx + rax*8]       # A[i   .. i+3]
    vmovupd ymm3, [rdx + rax*8 + 8]   # A[i+1 .. i+4]
    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vmulpd  ymm1, ymm1, ymm0          # multiply by 1/3
    vmovupd [rcx + rax*8], ymm1       # store to B[i .. i+3]
    add     rax, 4
    cmp     rax, r9
    jle     vec_loop1

scalar1:
    vzeroupper                        # avoid AVX→SSE transition penalty
    cmp     rax, r10
    jg      end_first

scalar_loop1:
    movsd   xmm1, [rdx + rax*8 - 8]
    addsd   xmm1, [rdx + rax*8]
    addsd   xmm1, [rdx + rax*8 + 8]
    mulsd   xmm1, xmm0
    movsd   [rcx + rax*8], xmm1
    inc     rax
    cmp     rax, r10
    jle     scalar_loop1

end_first:

    # ===== Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 =====
    mov     rax, 1
    cmp     rax, r9
    jg      scalar2

vec_loop2:
    vmovupd ymm1, [rcx + rax*8 - 8]   # B[i-1 .. i+2]
    vmovupd ymm2, [rcx + rax*8]       # B[i   .. i+3]
    vmovupd ymm3, [rcx + rax*8 + 8]   # B[i+1 .. i+4]
    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vmulpd  ymm1, ymm1, ymm0
    vmovupd [rdx + rax*8], ymm1       # store to A[i .. i+3]
    add     rax, 4
    cmp     rax, r9
    jle     vec_loop2

scalar2:
    vzeroupper
    cmp     rax, r10
    jg      end_second

scalar_loop2:
    movsd   xmm1, [rcx + rax*8 - 8]
    addsd   xmm1, [rcx + rax*8]
    addsd   xmm1, [rcx + rax*8 + 8]
    mulsd   xmm1, xmm0
    movsd   [rdx + rax*8], xmm1
    inc     rax
    cmp     rax, r10
    jle     scalar_loop2

end_second:

    dec     r11
    jnz     outer_loop
    ret

.size jacobi1d, .-jacobi1d
