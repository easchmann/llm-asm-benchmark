# heat3d - 3D heat equation update
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64: rdi=tsteps, rsi=n, rdx=A, rcx=B

.text
.globl heat3d
.type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = 2*tsteps (half-steps)
    leaq    0(,%rdi,2), %rdi

    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %r15
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    # Load 0.125 broadcast into ymm15
    vpcmpeqd    %xmm0, %xmm0, %xmm0
    vmovd       %xmm0, %xmm1
    # Actually, let's just use a constant. 0.125 = 1/8.
    # We can construct it or load from data.
    # Simpler: use vcvtsi2sd or just use the immediate approach.
    # 0.125 in double is 0x3F70000000000000
    # Let's just use a movapd from a constant in rodata, or construct.
    # Construct 0.125:
    # Actually, 0.125 = 2^-3. We can use:
    #   vmovapd with a constant, or
    #   vcvtsi2sd $1, ... no, that's integer to double.
    # Let's just hardcode it.
    # 0.125 = 0x3F70000000000000
    .section .rodata
.Lconst0125:
    .quad 0x3F70000000000000  # 0.125
    .quad 0x3F70000000000000  # 0.125
    .quad 0x3F70000000000000  # 0.125
    .quad 0x3F70000000000000  # 0.125
    .section .text

    vmovapd   .Lconst0125(%rip), %ymm15

    # r11 = vector loop end for k: 1 + ((n-2) & -4)
    # i.e., the largest value k_end such that we can do vector loads/stores
    # We need k from 1 to n-2 inclusive. Vector loads 4 doubles.
    # k must satisfy k >= 1 and k+3 <= n-2, so k <= n-5.
    # Wait, the plan says r11 = 1 + ((n - 2) & -4).
    # Let me reconsider. The interior k range is [1, n-2].
    # For vector operations (4 elements), we need k, k+1, k+2, k+3 all in [1, n-2].
    # So k <= n-2-3 = n-5.
    # The plan's formula: 1 + ((n-2) & -4). Let's check for n=6: (6-2)&-4 = 4&-4 = 4, 1+4=5.
    # Interior k: 1,2,3,4. Vector part: k=1 (covers 1-4), k=5? No, 5 > n-2=4.
    # Hmm, let me think again. If r11 is the exclusive end, then k < r11.
    # For n=6, interior k = 1,2,3,4. r11 should be 5.
    # (n-2) & -4 = 4 & -4 = 4. 1 + 4 = 5. Yes, k < 5 means k=1,2,3,4 but vector step 4 means k=1, then k=5. So only k=1 is vector, k=2,3,4 are scalar.
    # Wait, that's not right either. Let me re-read: "Vector part: k from 1 while k < r11, step 4."
    # For n=6: r11=5, k=1 < 5, process 4 elements (k=1,2,3,4). Then k=5, 5<5 false. So all 4 interior points done in vector. Good.
    # For n=7: interior k=1,2,3,4,5. (7-2)&-4 = 5&-4 = 4. 1+4=5. k=1 < 5, process 4 (k=1-4). k=5, 5<5 false. Scalar for k=5. Good.
    # For n=8: interior k=1-6. (8-2)&-4 = 6&-4 = 4. 1+4=5. k=1 < 5, process 4 (k=1-4). k=5, 5<5 false. Scalar for k=5,6. Good.
    # For n=9: interior k=1-7. (9-2)&-4 = 7&-4 = 4. 1+4=5. k=1 < 5, process 4 (k=1-4). k=5, 5<5 false. Scalar for k=5,6,7. Good.
    # For n=10: interior k=1-8. (10-2)&-4 = 8&-4 = 8. 1+8=9. k=1 < 9, process 4 (k=1-4). k=5 < 9, process 4 (k=5-8). k=9, 9<9 false. All done in vector. Good.
    
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    addq    $1, %r11

    # Main loop over half-steps
    # rdi = number of half-steps remaining
.Lhalfstep_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    # rdx = source, rcx = destination
    # i loop: i from 1 to n-2
    # We'll use a counter. Let's use r14 as i counter, or just use a simple loop.
    # Actually, let me use: r14 = i (from 1 to n-2)
    movq    $1, %r14
.Li_loop:
    cmpq    -2(%rsi), %r14    # i < n-1, i.e., i <= n-2
    jg      .Lnext_halfstep

    # j loop: j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    cmpq    -2(%rsi), %r9
    jg      .Lnext_i

    # Compute line pointers for (i, j)
    # offset = (i*n + j)*n * 8 = (i*n + j)*r15/8 ... wait, r15 = 8*n*n
    # Actually, offset in bytes = 8 * (i*n + j) * n = (i*n + j) * r15
    # Since r15 = 8*n*n.
    # Let me compute: tmp = i*n + j, then offset = tmp * r15
    # But i is in r14, j is in r9, n is in rsi.
    # tmp = r14 * rsi + r9
    # offset = tmp * r15
    
    movq    %r14, %rax
    imulq   %rsi, %rax       # rax = i*n
    addq    %r9, %rax        # rax = i*n + j
    imulq   %r15, %rax       # rax = (i*n+j) * 8*n*n = byte offset

    leaq    0(%rdx,%rax), %rax   # rax = source line start (i, j, 0)
    leaq    0(%rcx,%rax), %r14   # r14 = dest line start (i, j, 0)
    
    # rax = src + (i,j,0), r14 = dst + (i,j,0)
    # rbx = src + (i-1, j, 0) = rax - r15
    # rbp = src + (i+1, j, 0) = rax + r15
    # r12 = src + (i, j-1, 0) = rax - 8*n
    # r13 = src + (i, j+1, 0) = rax + 8*n
    
    leaq    -(%r15)(%rax), %rbx  # src (i-1, j, 0)
    leaq    (%r15)(%rax), %rbp   # src (i+1, j, 0)
    
    # 8*n
    movq    %rsi, %r11
    shlq    $3, %r11              # r11 = 8*n
    
    leaq    -(%r11)(%rax), %r12  # src (i, j-1, 0)
    leaq    (%r11)(%rax), %r13   # src (i, j+1, 0)
    
    # k loop
    # Vector part: k from 1 to r11-1 (exclusive), step 4
    # r11 was clobbered! Let me save it.
    
    # I need to recompute r11 or save it. Let me save it.
    # Actually, I clobbered r11. Let me use a different register or recompute.
    # Let me use r15 temporarily? No, r15 is 8*n*n.
    # Let me just recompute it. Or better, save it before.
    
    # Let me restructure: save the vector end in a register.
    # Actually, let me just recompute: vec_end = 1 + ((n-2) & -4)
    movq    %rsi, %r11
    leaq    -2(%r11), %r11
    andq    $-4, %r11
    addq    $1, %r11
    
    movq    $1, %r10          # k = 1
.Lk_vec_loop:
    cmpq    %r11, %r10
    jge     .Lk_scalar_start

    # c = rax + 8*k
    leaq    0(%rax,%r10,8), %rcx   # rcx = src + (i,j,k)
    # Wait, I'm using rcx but it's the destination pointer!
    # I need to be careful. Let me use a different register.
    # rax = src line, r14 = dst line, rbx = src(i-1,j), rbp = src(i+1,j), r12 = src(i,j-1), r13 = src(i,j+1)
    # Free registers: rax is used, let me use rax for base and add 8*k.
    # Actually, let me use: 
    #   c = rax + 8*k  -> I can compute with leaq
    #   But rax is the line start. Let me use a temp.
    
    # Let me use %rax as the base and compute addresses on the fly.
    # c_addr = rax + 8*k
    # We need:
    #   di = (rbp + 8*k) - 2*(rax + 8*k) + (rbx + 8*k)
    #   dj = (r13 + 8*k) - 2*(rax + 8*k) + (r12 + 8*k)
    #   dk = (rax + 8*k + 8) - 2*(rax + 8*k) + (rax + 8*k - 8)
    
    # Load center (4 doubles)
    vmovupd   0(%rax,%r10,8), %ymm0    # center
    
    # Load neighbors for i-direction
    vmovupd   0(%rbp,%r10,8), %ymm1    # i+1
    vmovupd   0(%rbx,%r10,8), %ymm2    # i-1
    
    # d_i = ymm1 - 2*ymm0 + ymm2 = (ymm1 + ymm2) - 2*ymm0
    vaddpd    %ymm0, %ymm2, %ymm3      # ymm3 = center + (i-1)
    vaddpd    %ymm0, %ymm1, %ymm4      # ymm4 = center + (i+1)
    vaddpd    %ymm3, %ymm4, %ymm3      # ymm3 = 2*center + (i-1) + (i+1)
    vsubpd    %ymm0, %ymm3, %ymm3      # ymm3 = center + (i-1) + (i+1) - center = (i-1) + (i+1) + center
    # Wait, that's not right. d_i = (i+1) - 2*center + (i-1)
    # = (i+1) + (i-1) - 2*center
    
    vaddpd    %ymm1, %ymm2, %ymm3      # ymm3 = (i+1) + (i-1)
    vsubpd    %ymm0, %ymm3, %ymm3      # ymm3 = (i+1) + (i-1) - center
    vsubpd    %ymm0, %ymm3, %ymm3      # ymm3 = (i+1) + (i-1) - 2*center = d_i
    
    # d_j similarly
    vmovupd   0(%r13,%r10,8), %ymm4    # j+1
    vmovupd   0(%r12,%r10,8), %ymm5    # j-1
    
    vaddpd    %ymm4, %ymm5, %ymm4      # ymm4 = (j+1) + (j-1)
    vsubpd    %ymm0, %ymm4, %ymm4      # ymm4 = (j+1) + (j-1) - center
    vsubpd    %ymm0, %ymm4, %ymm4      # ymm4 = d_j
    
    # d_k: (k+1) - 2*center + (k-1)
    vmovupd   8(%rax,%r10,8), %ymm5    # k+1
    vmovupd   -8(%rax,%r10,8), %ymm1   # k-1
    
    vaddpd    %ymm5, %ymm1, %ymm5      # ymm5 = (k+1) + (k-1)
    vsubpd    %ymm0, %ymm5, %ymm5      # ymm5 = (k+1) + (k-1) - center
    vsubpd    %ymm0, %ymm5, %ymm5      # ymm5 = d_k
    
    # result = center + 0.125 * (d_i + d_j + d_k)
    vaddpd    %ymm3, %ymm4, %ymm3      # ymm3 = d_i + d_j
    vaddpd    %ymm5, %ymm3, %ymm3      # ymm3 = d_i + d_j + d_k
    vmulpd    %ymm15, %ymm3, %ymm3     # ymm3 = 0.125 * (d_i + d_j + d_k)
    vaddpd    %ymm0, %ymm3, %ymm3      # ymm3 = center + 0.125*(...)
    
    # Store to destination
    vmovupd   %ymm3, 0(%r14,%r10,8)
    
    addq    $4, %r10
    jmp     .Lk_vec_loop

.Lk_scalar_start:
    # Scalar part: k from current r10 to n-2 inclusive
    # r10 might be >= n-2 already
.Lk_scalar_loop:
    cmpq    -2(%rsi), %r10
    jge     .Lnext_j

    # c = rax + 8*k
    vmovsd    0(%rax,%r10,8), %xmm0
    # di = (rbp+8k) - 2*c + (rbx+8k)
    vmovsd    0(%rbp,%r10,8), %xmm1
    vmovsd    0(%rbx,%r10,8), %xmm2
    vaddsd    %xmm1, %xmm2, %xmm3
    vsubsd    %xmm0, %xmm3, %xmm3
    vsubsd    %xmm0, %xmm3, %xmm3    # xmm3 = di
    
    # dj
    vmovsd    0(%r13,%r10,8), %xmm4
    vmovsd    0(%r12,%r10,8), %xmm5
    vaddsd    %xmm4, %xmm5, %xmm4
    vsubsd    %xmm0, %xmm4, %xmm4
    vsubsd    %xmm0, %xmm4, %xmm4    # xmm4 = dj
    
    # dk
    vmovsd    8(%rax,%r10,8), %xmm5
    vmovsd    -8(%rax,%r10,8), %xmm1
    vaddsd    %xmm5, %xmm1, %xmm5
    vsubsd    %xmm0, %xmm5, %xmm5
    vsubsd    %xmm0, %xmm5, %xmm5    # xmm5 = dk
    
    # result = c + 0.125*(di+dj+dk)
    vaddsd    %xmm3, %xmm4, %xmm3
    vaddsd    %xmm5, %xmm3, %xmm3
    vmulsd    %xmm15, %xmm3, %xmm3
    vaddsd    %xmm0, %xmm3, %xmm3
    
    vmovsd    %xmm3, 0(%r14,%r10,8)
    
    addq    $1, %r10
    jmp     .Lk_scalar_loop

.Lnext_j:
    addq    $1, %r9
    jmp     .Lj_loop

.Lnext_i:
    addq    $1, %r14
    jmp     .Li_loop

.Lnext_halfstep:
    # Swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalfstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size heat3d, .-heat3d
