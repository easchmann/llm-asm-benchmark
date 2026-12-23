    .file   "scal.s"
    .globl  scal
    .text
    .p2align 4

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a

    # Save n in rcx (we'll use it as the scalar loop counter for the tail)
    mov     rdi, rcx

    # Check if n < 4, if so skip vector part
    cmp     rdi, 4
    jbe     .Lscalar_loop

    # Vector part: process 4 doubles at a time using AVX
    # Broadcast a to ymm0
    vmovsd  ymm0, xmm0          # low qword = a, rest zero
    vbroadcastsd ymm0, ymm0    # broadcast a to all 4 lanes

    # Save n for vector loop limit
    # We want to process while i < (n & ~3), i.e., up to the multiple of 4 <= n
    # Let's compute n & ~3
    and     rax, rdi, -4        # rax = n & ~3 (end of vector part)

.Lvector_loop:
    cmp     rcx, rax
    jae     .Lscalar_loop

    # Load 4 doubles from x + rcx*8
    vmovupd ymm1, (%rsi, %rcx, 8)
    vmulpd  ymm1, ymm1, ymm0
    vmovupd (%rsi, %rcx, 8), ymm1

    add     rcx, 4
    jmp     .Lvector_loop

.Lscalar_loop:
    # Process remaining elements (n - rcx) one by one
    cmp     rcx, rdi
    je      .Ldone

    # a is in xmm0 (low qword). We can use vzeroupper later.
    # Actually, ymm0 has a broadcast, but for scalar we just need the low 64 bits.
    # Let's use the original a from xmm0 or just extract from ymm0.
    # Since we broadcasted a into ymm0, the low 64 bits of ymm0 is a.
    # But we can just use xmm0 directly if we keep track. Actually xmm0 was the input.
    # Let's just use the low part of ymm0 or reload. Simpler: use xmm0.
    # Wait, we overwrote nothing in xmm0. The input a is still in xmm0? 
    # No, we did vmovsd ymm0, xmm0, then vbroadcastsd. xmm0 is unchanged.
    # So a is in xmm0.

.Lscalar_body:
    vmulsd  xmm0, (%rsi, %rcx, 8), xmm0
    vmovsd  (%rsi, %rcx, 8), xmm0
    inc     rcx
    cmp     rcx, rdi
    jb      .Lscalar_body

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
