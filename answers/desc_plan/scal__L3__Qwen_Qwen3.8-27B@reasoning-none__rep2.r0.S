# x86-64 Linux, System V calling convention
# void scal(long n, double a, double *x)
# Arguments:
#   rdi = n
#   xmm0 = a (first double argument)
#   rsi = x (second integer/pointer argument)

    .text
    .globl scal

scal:
    # Move 'a' from xmm0 to xmm1 (we'll broadcast it to ymm1)
    # Keep original in xmm0 just in case, but we only need the value
    movapd xmm1, xmm0

    # Broadcast 'a' to all 4 lanes of ymm1
    # vinsertf128 ymm1, ymm1, xmm1, 1
    # Then we need to make sure the lower part is also a.
    # Actually, movddup ymm, xmm is the simplest way if available.
    # vdppd? No.
    # vinsertf128 ymm1, ymm1, xmm1, 1 works if xmm1 low part is a.
    # Let's use vinsertf128 to be safe, or vmovddup?
    # vmovddup ymm1, xmm1 is ideal. Is it AVX? Yes, VEX-encoded.
    
    vmovddup ymm1, xmm1

    # rcx = n / 4 (vector iterations)
    # rdi = n % 4 (scalar iterations)
    mov rcx, rdi
    shr rcx, 2
    and rdi, 3

    # Check if there are any vector iterations
    test rcx, rcx
    jz .Lscalar_loop

.Lvector_loop:
    # Load 4 doubles (32 bytes) unaligned
    vmovupd ymm0, (rsi)
    
    # Multiply by 'a' (broadcast in ymm1)
    vmulpd ymm0, ymm0, ymm1
    
    # Store back
    vmovupd (rsi), ymm0
    
    # Advance pointer by 32 bytes
    add rsi, 32
    
    # Decrement counter
    dec rcx
    jnz .Lvector_loop

.Lscalar_loop:
    # Check if there are any remaining scalar elements
    test rdi, rdi
    jz .Lend

.Lscalar_iter:
    # Load 1 double
    movsd xmm0, (rsi)
    
    # Multiply by 'a' (in xmm1, low 64 bits)
    mulsd xmm0, xmm1
    
    # Store back
    movsd (rsi), xmm0
    
    # Advance pointer by 8 bytes
    add rsi, 8
    
    # Decrement counter
    dec rdi
    jnz .Lscalar_iter

.Lend:
    # Clear upper parts of YMM registers to avoid SSE/AVX transition penalty
    vzeroupper
    
    ret
