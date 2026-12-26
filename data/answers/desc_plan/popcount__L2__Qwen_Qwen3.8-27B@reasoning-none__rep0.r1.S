    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Arguments:
    # rdi = a (const unsigned long *)
    # rsi = counts (long *)
    # rdx = n (long)

    # Use r8 for source pointer, r9 for destination pointer
    mov r8, rdi
    mov r9, rsi

    # Load masks into YMM registers
    vmovdqa ymm3, ymm_mask_55
    vmovdqa ymm2, ymm_mask_33
    vmovdqa ymm1, ymm_mask_0f

    # Check if n >= 8
    cmp rdx, 8
    jb .Ltail_start

.Lmain_loop:
    # Load 8 x 64-bit integers from a
    vmovdqa ymm0, (r8)

    # Popcount sequence on ymm0
    # Step 1: x = x - ((x >> 1) & 0x5555...)
    vpsrlq ymm4, ymm0, 1
    vpand ymm4, ymm4, ymm3
    vpsubq ymm0, ymm0, ymm4

    # Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq ymm4, ymm0, 2
    vpand ymm4, ymm4, ymm2
    vpand ymm5, ymm0, ymm2
    vpaddq ymm0, ymm4, ymm5

    # Step 3: x = (x + (x >> 4)) & 0x0F0F...
    vpsrlq ymm4, ymm0, 4
    vpaddq ymm0, ymm0, ymm4
    vpand ymm0, ymm0, ymm1

    # Step 4: x = x + (x >> 8)
    vpsrlq ymm4, ymm0, 8
    vpaddq ymm0, ymm0, ymm4

    # Step 5: x = x + (x >> 16)
    vpsrlq ymm4, ymm0, 16
    vpaddq ymm0, ymm0, ymm4

    # Step 6: x = x + (x >> 32)
    vpsrlq ymm4, ymm0, 32
    vpaddq ymm0, ymm0, ymm4

    # Store result
    vmovdqa (r9), ymm0

    # Update pointers and counter
    add r8, 64
    add r9, 64
    sub rdx, 8

    cmp rdx, 8
    jae .Lmain_loop

.Ltail_start:
    # Handle remaining 1-7 elements
    jz .Ldone

.Ltail_loop:
    mov rax, (r8)
    popcnt rax, rax
    mov (r9), rax
    add r8, 8
    add r9, 8
    dec rdx
    jnz .Ltail_loop

.Ldone:
    ret

    .section .rodata
    .align 32
ymm_mask_55:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
ymm_mask_33:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
ymm_mask_0f:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
