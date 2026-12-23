    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Broadcast 'a' to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # total_bytes = n * 8
    movq %rdi, %rdx
    shlq $3, %rdx         # rdx = n * 8

    # Check if there's at least 32 bytes to process
    cmpq $32, %rdx
    jb .Lvec_done

    xorq %rcx, %rcx       # i = 0 (byte offset)

.Lvloop:
    # Load 4 doubles, multiply by a, store back
    vmovupd (%rsi,%rcx), %ymm0
    vmulpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rsi,%rcx)

    addq $32, %rcx

    # Check if at least 32 bytes remain
    movq %rdx, %rax
    subq %rcx, %rax
    cmpq $32, %rax
    jae .Lvloop

.Lvec_done:
    # If we've processed everything, done
    cmpq %rcx, %rdx
    je .Ldone

    # Scalar tail loop
.Ltail:
    vmovsd (%rsi,%rcx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx)
    addq $8, %rcx
    cmpq %rcx, %rdx
    jne .Ltail

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
