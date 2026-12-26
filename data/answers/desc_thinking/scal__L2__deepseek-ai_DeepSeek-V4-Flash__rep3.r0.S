.globl scal
.text

scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    # Loop unrolling: handle 4 elements per iteration (AVX2)
    movq %rdi, %rcx       # rcx = n
    testq %rcx, %rcx
    jz .Ldone             # if n == 0, return

    # Broadcast scalar a into ymm0 for AVX
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles at a time
    xorq %rax, %rax       # offset = 0
.Lloop:
    cmpq $4, %rcx         # check if at least 4 elements remain
    jl .Lscalar_tail      # if less than 4, jump to scalar tail
    vmulpd (%rsi,%rax), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi,%rax)
    addq $32, %rax        # advance 4 doubles = 32 bytes
    subq $4, %rcx
    jmp .Lloop

.Lscalar_tail:
    # Handle remaining 0-3 elements
    testq %rcx, %rcx
    jz .Ldone
.Lscalar_loop:
    movsd (%rsi,%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax)
    addq $8, %rax
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper            # clean up AVX state
    ret
