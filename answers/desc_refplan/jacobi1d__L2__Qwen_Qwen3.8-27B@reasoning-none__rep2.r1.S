    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi1d:
    # rdi = 2 * tsteps (number of half-steps)
    lea    rdi, [rdi + rdi]

    # r8 = 1 + ((n - 2) & -4)  -- end of vector region (exclusive)
    mov    r8, rsi
    sub    r8, 2                # n - 2
    and    r8, -4               # (n-2) & -4
    inc    r8                   # 1 + ((n-2) & -4)

    # r9 = n - 1 (exclusive end for scalar loop over interior indices)
    dec    r9                   # r9 is not yet set; let's use rsi
    # Actually rsi still holds n. Let me set r9 = n - 1
    mov    r9, rsi
    dec    r9                   # r9 = n - 1

    # Load 3.0 broadcast into ymm2
    movapd ymm2, [rel .Lconst_3.0]

.Lhalf_step:
    test   rdi, rdi
    jle    .Ldone

    # Vector part: i = 1, 5, 9, ... while i < r8
    # Use pointer-based approach for clarity:
    # src_ptr starts at rdx (src[0]), but we need src[i-1] where i=1 -> src[0]
    # Actually, let's use index-based with rax as i.
    # But to avoid repeated multiplication, let's use pointers.
    # 
    # Alternative: use r10 for i (index), and compute offsets.
    # Let me just use the index approach with careful register usage.
    #
    # Available scratch: rax, r10, r11
    # rdi = remaining half-steps, rsi = n, rdx = src, rcx = dst, r8 = vec_end, r9 = scalar_end
    
    # Vector loop
    mov    rax, 1               # i = 1
    cmp    rax, r8
    jge    .Lvec_done

.Lvec_loop:
    # Compute 8*i in r10
    mov    r10, rax
    shl    r10, 3               # r10 = 8*i

    # Load three vectors
    vmovupd ymm0, [rdx + r10 - 8]   # src[i-1 .. i+2]
    vmovupd ymm1, [rdx + r10]       # src[i   .. i+3]
    vmovupd ymm3, [rdx + r10 + 8]   # src[i+1 .. i+4]

    # Sum
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3

    # Divide by 3.0
    vdivpd ymm0, ymm0, ymm2

    # Store to dst[i .. i+3]
    vmovupd [rcx + r10], ymm0

    # Next i
    add    rax, 4
    cmp    rax, r8
    jl     .Lvec_loop

.Lvec_done:
    # Scalar loop: i from max(1, rax) to r9-1 (inclusive), i.e., while i < r9
    # After vector loop, rax >= r8. If no vector iterations, rax = 1.
    # We need to process i from rax to r9-1.
    cmp    rax, r9
    jge    .Lscalar_done

.Lscalar_loop:
    mov    r10, rax
    shl    r10, 3               # r10 = 8*i

    movsd  xmm0, [rdx + r10 - 8]
    movsd  xmm1, [rdx + r10]
    addsd  xmm0, xmm0, xmm1
    movsd  xmm1, [rdx + r10 + 8]
    addsd  xmm0, xmm0, xmm1
    divsd  xmm0, [rel .Lconst_3.0]
    movsd  [rcx + r10], xmm0

    inc    rax
    cmp    rax, r9
    jl     .Lscalar_loop

.Lscalar_done:
    # Swap src and dst
    xchg   rdx, rcx

    # Decrement half-steps
    dec    rdi
    jmp    .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 16
.Lconst_3.0:
    .doubles 3.0, 3.0, 3.0, 3.0
    .size    .Lconst_3.0, 32
