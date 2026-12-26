    .text
    .globl scal
    .type scal, @function
scal:
    // Broadcast scalar a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    // Loop over full 4-element vectors
    movq %rdi, %rcx          // rcx = n
    shrq $2, %rcx            // rcx = n / 4
    je .Ltail

.Lvecloop:
    vmovupd (%rsi), %ymm1    // load 4 doubles (possibly unaligned)
    vmulpd %ymm0, %ymm1, %ymm1 // multiply each by a
    vmovupd %ymm1, (%rsi)    // store result
    addq $32, %rsi           // advance pointer by 4*sizeof(double)
    decq %rcx
    jne .Lvecloop

.Ltail:
    // Handle remaining 0-3 elements
    movq %rdi, %rcx
    andq $3, %rcx
    je .Ldone

.Lscalar:
    vmovsd (%rsi), %xmm1     // load one double
    vmulsd %xmm0, %xmm1, %xmm1 // multiply by a
    vmovsd %xmm1, (%rsi)     // store result
    addq $8, %rsi            // advance pointer by one double
    decq %rcx
    jne .Lscalar

.Ldone:
    ret
.size scal, .-scal
