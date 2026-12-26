    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# For each timestep:
#   m = n - 2 elements to update (indices 1 .. n-2 -> local index k = 0 .. m-1):
#     B[1+k] = (A[k] + A[1+k] + A[2+k]) / 3
#   then:
#     A[1+k] = (B[k] + B[1+k] + B[2+k]) / 3
#
# Vector main loop processes 8 doubles per iteration with unaligned loads
# shifted by 0, +1 and +2 elements; remainder handled scalar.
# All memory accesses stay within A[0..n-1] / B[0..n-1] (see bounds check in
# comments), boundary elements 0 and n-1 are never written.

jacobi1d:
    test    rdi, rdi
    jz      .Ldone

.Ltime_step:
    # r10 = m = n - 2, r11 = number of elements handled by SIMD = m & ~7
    mov     r10, rsi
    sub     r10, 2                  # r10 = m
    mov     r11, r10
    and     r11, -8                 # r11 = SIMD element count (multiple of 8)

    # ---------------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------------
    xor     eax, eax                # rax = k
.Lvec_B:
    # Last chunk starts at k = r11-8; loads touch A[k .. k+9] with
    # k+9 = r11+1 <= m+1 = n-1, so all reads are in bounds.
    vmovupd ymm0, [rdx + rax*8]         # A[k .. k+7]
    vmovupd ymm1, [rdx + rax*8 + 8]     # A[k+1 .. k+8]
    vmovupd ymm2, [rdx + rax*8 + 16]    # A[k+2 .. k+9]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, [rip + .Linv3]  # multiply by 1/3
    # Store writes B[1+k .. 1+k+7]; max index 1+(r11-8)+7 = r11 <= m = n-2.
    vmovupd [rcx + rax*8 + 8], ymm0
    add     rax, 8
    cmp     rax, r11
    jb      .Lvec_B
.Ltail_B:
    cmp     rax, r10
    jae     .Ltail_B_done
    # k in [r11, m-1]; reads A[k], A[k+1], A[k+2] with k+2 <= m+1 = n-1.
    vmovsd  xmm0, [rdx + rax*8]
    vaddsd  xmm0, xmm0, [rdx + rax*8 + 8]
    vaddsd  xmm0, xmm0, [rdx + rax*8 + 16]
    vmulsd  xmm0, xmm0, [rip + .Linv3]
    vmovsd  [rcx + rax*8 + 8], xmm0     # B[1+k]
    add     rax, 1
    jmp     .Ltail_B
.Ltail_B_done:

    # ---------------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------------
    xor     eax, eax
.Lvec_A:
    # Reads B[k], B[k+1], B[k+2], all in bounds (same analysis as above);
    # B[0] and B[n-1] still hold their original values as required.
    vmovupd ymm0, [rcx + rax*8]
    vmovupd ymm1, [rcx + rax*8 + 8]
    vmovupd ymm2, [rcx + rax*8 + 16]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, [rip + .Linv3]
    vmovupd [rdx + rax*8 + 8], ymm0     # A[1+k .. 1+k+7]
    add     rax, 8
    cmp     rax, r11
    jb      .Lvec_A
.Ltail_A:
    cmp     rax, r10
    jae     .Ltail_A_done
    vmovsd  xmm0, [rcx + rax*8]
    vaddsd  xmm0, xmm0, [rcx + rax*8 + 8]
    vaddsd  xmm0, xmm0, [rcx + rax*8 + 16]
    vmulsd  xmm0, xmm0, [rip + .Linv3]
    vmovsd  [rdx + rax*8 + 8], xmm0     # A[1+k]
    add     rax, 1
    jmp     .Ltail_A
.Ltail_A_done:

    dec     rdi
    jnz     .Ltime_step
.Ldone:
    vzeroupper
    ret

.size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  32
.Linv3:
    # double 1.0/3.0 = 0x3FD5555555555555 (32-byte aligned for AVX ops)
    .quad   0x3fd5555555555555
