    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V AMD64 calling convention
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B

trmm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %rbx          # rbx = m
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r13          # r13 = B

    # Allocate temp buffer for one row: n*8 bytes, aligned to 32
    movq    %r12, %rax
    shlq    $3, %rax            # n*8
    addq    $31, %rax
    andq    $-32, %rax          # align to 32 bytes
    subq    %rax, %rsp
    movq    %rsp, %rbp          # rbp = temp buffer pointer

    # Precompute strides
    movq    %rbx, %rax
    shlq    $3, %rax            # m*8 (A row stride)
    movq    %rax, %r15          # r15 = A row stride in bytes

    movq    %r12, %rax
    shlq    $3, %rax            # n*8 (B row stride in bytes)
    movq    %r11, %rcx          # save old r11 (we'll use it as scratch)
    movq    %rax, %r11          # r11 = B row stride in bytes
    # Note: we saved old r11 in rcx; we'll restore later.

    # Outer loop over i = 0 .. m-1
    xorq    %r10, %r10          # r10 = i
.Louter:
    cmp     %rbx, %r10
    jge     .Ldone_outer

    # Copy B[i] to temp buffer
    #   temp[k] = B[i*n + k], for k=0..n-1
    # compute &B[i][0] = B + i*n*8 = r13 + r10*r11
    movq    %r10, %rax
    imulq   %r11, %rax          # i * stride_B
    addq    %r13, %rax          # + B
    movq    %rax, %r8           # r8 = &B[i][0]
    movq    %rbp, %r9           # r9 = temp pointer

    # Handle full AVX chunks (4 doubles)
    xorq    %rcx, %rcx          # k = 0
    movq    %r12, %rax
    andq    $-4, %rax           # number of 4-double chunks (floor)
    testq   %rax, %rax
    jz      .Lcopy_chunks_done

.Lcopy_chunk:
    vmovupd (%r8), %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    addq    $4, %rcx
    subq    $4, %rax
    jnz     .Lcopy_chunk

.Lcopy_chunks_done:
    # Handle SSE chunks if any (2 doubles)
    movq    %r12, %rax
    andq    $2, %rax
    testq   %rax, %rax
    jz      .Lcopy_ss_done

.Lcopy_sse:
    movupd  (%r8), %xmm0
    movupd  %xmm0, (%r9)
    addq    $16, %r8
    addq    $16, %r9
    addq    $2, %rcx
    subq    $2, %rax
    jnz     .Lcopy_sse

.Lcopy_ss_done:
    # Handle scalar remainder
    cmp     %r12, %rcx
    jge     .Lcopy_done
.Lcopy_scalar:
    movsd   (%r8), %xmm0
    movsd   %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    incq    %rcx
    cmp     %r12, %rcx
    jl      .Lcopy_scalar

.Lcopy_done:

    # Inner loop over j = i+1 .. m-1
    leaq    1(%r10), %rax           # j = i+1
.Linner_j:
    cmp     %rbx, %rax
    jge     .Ldone_inner_j

    # Load a_val = A[j*m + i] = A[j][i]
    #   offset = j*m + i  (row-major)
    movq    %rax, %rdx
    imulq   %rbx, %rdx              # j*m
    addq    %r10, %rdx              # + i
    shlq    $3, %rdx                # *8
    movq    (%r14,%rdx), %xmm1      # xmm1 = a_val (low 64 bits)
    vbroadcastsd %xmm1, %ymm1       # ymm1 = a_val broadcasted

    # Pointer to B[j] row
    # compute &B[j][0] = B + j*n*8 = r13 + j*r11
    movq    %rax, %rdx
    imulq   %r11, %rdx              # j * stride_B
    addq    %r13, %rdx              # + B
    movq    %rdx, %r8               # r8 = &B[j][0]
    # Pointer to temp row
    movq    %rbp, %r9               # r9 = &temp[0]

    # Process columns in chunks
    xorq    %rcx, %rcx              # k = 0
    movq    %r12, %rdx
    andq    $-4, %rdx               # number of 4 doubles
    testq   %rdx, %rdx
    jz      .Ladd_chunks_done

.Ladd_chunk:
    vmovupd (%r8), %ymm0            # B[j][k..k+3]
    vmulpd  %ymm1, %ymm0, %ymm0     # * a_val
    vaddpd  (%r9), %ymm0, %ymm0     # + temp[k..k+3]
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    addq    $4, %rcx
    subq    $4, %rdx
    jnz     .Ladd_chunk

.Ladd_chunks_done:
    # SSE remainder (2 doubles)
    movq    %r12, %rdx
    andq    $2, %rdx
    testq   %rdx, %rdx
    jz      .Ladd_sse_done

.Ladd_sse:
    movupd  (%r8), %xmm0
    vmulpd  %xmm1, %xmm0, %xmm0
    vaddpd  (%r9), %xmm0, %xmm0
    movupd  %xmm0, (%r9)
    addq    $16, %r8
    addq    $16, %r9
    addq    $2, %rcx
    subq    $2, %rdx
    jnz     .Ladd_sse

.Ladd_sse_done:
    # Scalar remainder
    cmp     %r12, %rcx
    jge     .Ladd_done
.Ladd_scalar:
    movsd   (%r8), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%r9), %xmm0
    movsd   %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    incq    %rcx
    cmp     %r12, %rcx
    jl      .Ladd_scalar

.Ladd_done:

    incq    %rax
    jmp     .Linner_j

.Ldone_inner_j:

    # Scale temp by alpha and store back to B[i]
    vbroadcastsd %xmm0, %ymm1       # alpha broadcasted
    # compute &B[i][0] = B + i*n*8 = r13 + r10*r11
    movq    %r10, %rdx
    imulq   %r11, %rdx              # i * stride_B
    addq    %r13, %rdx              # + B
    movq    %rdx, %r8               # r8 = &B[i][0]
    movq    %rbp, %r9               # r9 = temp pointer

    xorq    %rcx, %rcx
    movq    %r12, %rdx
    andq    $-4, %rdx
    testq   %rdx, %rdx
    jz      .Lscale_chunks_done

.Lscale_chunk:
    vmovupd (%r9), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    addq    $32, %r9
    addq    $4, %rcx
    subq    $4, %rdx
    jnz     .Lscale_chunk

.Lscale_chunks_done:
    movq    %r12, %rdx
    andq    $2, %rdx
    testq   %rdx, %rdx
    jz      .Lscale_sse_done

.Lscale_sse:
    movupd  (%r9), %xmm0
    vmulpd  %xmm1, %xmm0, %xmm0
    movupd  %xmm0, (%r8)
    addq    $16, %r8
    addq    $16, %r9
    addq    $2, %rcx
    subq    $2, %rdx
    jnz     .Lscale_sse

.Lscale_sse_done:
    cmp     %r12, %rcx
    jge     .Lscale_done
.Lscale_scalar:
    movsd   (%r9), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    addq    $8, %r8
    addq    $8, %r9
    incq    %rcx
    cmp     %r12, %rcx
    jl      .Lscale_scalar

.Lscale_done:

    incq    %r10
    jmp     .Louter

.Ldone_outer:

    # Deallocate temp buffer
    movq    %rbp, %rsp

    # Restore old r11 (we saved it in rcx earlier)
    movq    %rcx, %r11

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret
