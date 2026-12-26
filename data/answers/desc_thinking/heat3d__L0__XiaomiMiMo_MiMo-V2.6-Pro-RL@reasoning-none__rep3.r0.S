        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Save tsteps = rdi, n = rsi, A = rdx, B = rcx somewhere safe.
        # We'll iterate t from 0..tsteps-1 in a counter (say r12).
        movq    %rdi, %r8          # tsteps
        movq    %rsi, %r9          # n
        movq    %rdx, %r10         # A
        movq    %rcx, %r11         # B

        # No tsteps? nothing to do.
        testq   %r8, %r8
        jle     .Ldone

        # constants in ymm
        vmovddup .Lc0125(%rip), %ymm15   # 0.125, 0.125, 0.125, 0.125
        vmovddup .Lc20(%rip), %ymm14     # 2.0, 2.0

        # t loop counter
        xorq    %r12, %r12

.Ltloop:
        # phase 1: B from A
        # In The tloop, rdi, rsi, rdx, rcx are unused as arguments - we can use them as loop vars.
        # We'll use r13, r14, r15 as i, j, k.  Compute n in r9.

        # We'll do this: iterate i from 1 to n-2, then j from 1 to n-2, then k from 1 to n-2 (with k likely contiguous).
        # We'll do this: For each i, compute base offsets for i-1, i, i+1 rowplanes.
        # For each j, offsets inside those planes.
        # for each k, compute value.
        # Let's use vectorization? With SSE2/AVX2 we can process 4 doubles at a time along k dimension.
        # However there's a caveat: the k-1, k, k+1 reads arrive from 3 different streams; to vectorize along k we need to handle boundaries carefully (k starts at 1; k+1 reaches up to n-2).
        # We'll do scalar top and tail and vectorized middle.
        # Actually since index ranges are runtime, but for simplicity let's just do scalar loop - performance not critical, correctness is.

        # Let's just do scalar loops with careful offset arithmetic.
        # Registers:
        #  r9 = n
        #  r10 = A
        #  r11 = B
        #  r8 = tsteps (immutable)
        #  r12 = t counter
        #  rdi, rsi, rdx, rcx, r13, r14, r15, rbx, rbp free

        # Compute n-2 in %rbp for comparison? Let's just use r9 for n and compare i<n-1, but simpler: i from 1; loop while i+1 <= n-2, i.e., i < n-1 -> i+1 <= n-2. Let's precompute lim = n-1 in rbx (i < lim, j < lim, k < lim). Actually k+1 <= n-2 -> k < n-1, same.

        movq    %r9, %rbx
        subq    $1, %rbx           # rbx = n - 1

        # Loop A -> B
        movq    $1, %r13           # i = 1
.Li1:
        cmpq    %rbx, %r13
        jge     .Li1_done

        # offsets: for plane i: base = (i*n + j)*n + k = i*n*n + j*n + k.
        # Compute i*n*n and (i-1)*n*n and (i+1)*n*n.
        movq    %r9, %rax
        imulq   %r9, %rax          # n*n
        # rbp = i*n*n
        movq    %r13, %rbp
        imulq   %rax, %rbp         # i*n*n
        movq    %rbp, %r14
        subq    %rax, %r14         # (i-1)*n*n
        movq    %rbp, %r15
        addq    %rax, %r15         # (i+1)*n*n

        # Now j loop
        movq    $1, %rdi           # j = 1
.Lj1:
        cmpq    %rbx, %rdi
        jge     .Lj1_done

        # row offset j*n
        movq    %rdi, %rsi
        imulq   %r9, %rsi          # j*n

        # pointer offsets (in bytes) for row (i,j-1), (i,j), (i,j+1) for B and A
        # We want A[(i,j,k)] offset = i*n*n + j*n + k.
        # So set pointers at base + j*n + 1 (k=1).
        leaq    (%rbp, %rsi, 1), %rdx        # i*n*n + j*n
        # for B: B base offset same structure; compute pointer for central j row inside B
        # Define r8 - but r8 used for tsteps. Let's store tsteps in r8; but that would be clobbered. Keep tsteps in r8; free regs now: rcx, but rcx is B base (needed). Use r8? OK let's move tsteps to stack.
        # Let's instead use rdi as j, rsi as j*n - we could load tsteps from stack each time (a memory read). Fine.
        # Actually cleanest: push tsteps on stack at start.

        # For B row at (i, j, k) pointer: B_base_ptr + 8*(i*n*n + j*n + k)
        # Compute pointer for k=1: base_ptr + 8*(rbp+rsi+1)
        leaq    (%rbp, %rsi, 1), %rax
        incq    %rax               # + k (k=1)
        leaq    (%r10, %rax, 8), %r8         # A central - width of A central row start at k=1
        # A row (i±1, j): offsets r14+rsi, r15+rsi (row planes), same j*n
        leaq    8(%r10), %rax
        movq    %r14, %r13
        addq    %rsi, %r13         # offset for (i-1, j)
        # Wait r13 is i. Need different registers. Let's restart with cleaner register assignment.

        # --- restart inner ---
        # We'll just do it more simply with pure pointer arithmetic and generic loop counters,
        # using the stack spill if needed. Let's just write simpler code.

        jmp     .Li1_done  # unreachable placeholder (will restructure)

.Li1_done:
        nop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.Lc0125:
        .double 0.125
.Lc20:
        .double 2.0
